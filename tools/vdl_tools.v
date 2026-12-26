module tools

import json2 as json
import os
import vdl.frame
import vdl.io.codecs as vdlio
import vdl.lazy
import x.sketches

fn load_bounded_dataframe(rel_path string, format_in string, limit_rows int, policy ToolPolicy) !(string, frame.DataFrame) {
	safe_path := validate_workspace_path(policy.workspace_root, rel_path)!
	mut format := format_in.to_lower()
	if format !in ['auto', 'csv', 'jsonl', 'parquet'] {
		return error('vdl: unsupported format `${format}` (expected auto, csv, jsonl, or parquet)')
	}
	if format == 'auto' {
		lower := safe_path.to_lower()
		if lower.ends_with('.jsonl') || lower.ends_with('.ndjson') {
			format = 'jsonl'
		} else if lower.ends_with('.parquet') {
			format = 'parquet'
		} else if lower.ends_with('.csv') {
			format = 'csv'
		} else {
			return error('vdl: cannot infer format for `${rel_path}` (pass format=csv|jsonl|parquet)')
		}
	}
	if limit_rows < 1 || limit_rows > policy.max_query_rows {
		return error('vdl: limit_rows (${limit_rows}) must be in 1..${policy.max_query_rows}')
	}
	file_size := os.file_size(safe_path)
	if file_size > u64(policy.max_csv_bytes) {
		return error('vdl: file size (${file_size} B) exceeds max_csv_bytes (${policy.max_csv_bytes} B)')
	}
	df := match format {
		'jsonl' {
			vdlio.read_jsonl(safe_path, max_bytes: policy.max_csv_bytes, max_rows: limit_rows)!
		}
		'parquet' {
			vdlio.read_parquet(safe_path)!
		}
		else {
			vdlio.read_csv(safe_path, max_bytes: policy.max_csv_bytes, max_rows: limit_rows)!
		}
	}
	return format, df
}

// run_vdl_query_summary performs read-only bounded schema and summary inspection on a CSV, JSONL, or Parquet file inside `policy.workspace_root`.
pub fn run_vdl_query_summary(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['path', 'format', 'limit_rows'])!

	path_val := obj['path'] or { return error('vdl_query_summary: missing required field `path`') }
	rel_path := strict_string(path_val, 'path')!
	format_in := if fmt_val := obj['format'] {
		strict_string(fmt_val, 'format')!
	} else {
		'auto'
	}
	limit_rows := if lv := obj['limit_rows'] {
		strict_int(lv, 'limit_rows')!
	} else {
		policy.max_query_rows
	}

	format, df := load_bounded_dataframe(rel_path, format_in, limit_rows, policy)!
	return json.encode(summarize_dataframe(rel_path, format, df))
}

fn summarize_dataframe(rel_path string, format string, df frame.DataFrame) map[string]json.Any {
	mut col_summaries := []json.Any{cap: df.width()}
	for col in df.columns {
		mut entry := {
			'name':       json.Any(col.name)
			'dtype':      json.Any(col.dtype.str())
			'len':        json.Any(col.len())
			'null_count': json.Any(col.null_count())
		}
		if col.dtype in [.f64, .i64] && col.count() > 0 {
			if mn := col.min() {
				entry['min'] = json.Any(mn)
			}
			if mx := col.max() {
				entry['max'] = json.Any(mx)
			}
			if mean := col.mean() {
				entry['mean'] = json.Any(mean)
			}
		}
		col_summaries << json.Any(entry)
	}
	return {
		'path':    json.Any(rel_path)
		'format':  json.Any(format)
		'rows':    json.Any(df.height())
		'cols':    json.Any(df.width())
		'columns': json.Any(col_summaries)
	}
}

// run_vdl_filter_aggregate executes a bounded `vdl.lazy` filter, group-by aggregate, and query plan inspection.
pub fn run_vdl_filter_aggregate(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['path', 'format', 'filter_column', 'filter_op', 'filter_value', 'group_by',
		'agg_column', 'agg_op', 'limit'])!

	path_val := obj['path'] or {
		return error('vdl_filter_aggregate: missing required field `path`')
	}
	rel_path := strict_string(path_val, 'path')!
	format_in := if fv := obj['format'] { strict_string(fv, 'format')! } else { 'auto' }
	limit := if lv := obj['limit'] { strict_int(lv, 'limit')! } else { 100 }
	if limit < 1 || limit > 1000 {
		return error('vdl_filter_aggregate: limit (${limit}) must be in 1..1000')
	}

	format, df := load_bounded_dataframe(rel_path, format_in, policy.max_query_rows, policy)!
	mut lf := lazy.scan(df)

	if fcol_val := obj['filter_column'] {
		fcol := strict_string(fcol_val, 'filter_column')!
		fop := if ov := obj['filter_op'] {
			strict_string(ov, 'filter_op')!.to_lower()
		} else {
			'gt'
		}
		fval := obj['filter_value'] or {
			return error('vdl_filter_aggregate: `filter_column` requires `filter_value`')
		}
		lit := match fval {
			string { lazy.lit_str(fval) }
			bool { lazy.lit_bool(fval) }
			else { lazy.lit_f64(strict_f64(fval, 'filter_value')!) }
		}
		pred := match fop {
			'eq' { lazy.eq(lazy.col(fcol), lit) }
			'ne' { lazy.ne(lazy.col(fcol), lit) }
			'lt' { lazy.lt(lazy.col(fcol), lit) }
			'le' { lazy.le(lazy.col(fcol), lit) }
			'gt' { lazy.gt(lazy.col(fcol), lit) }
			'ge' { lazy.ge(lazy.col(fcol), lit) }
			else { return error('vdl_filter_aggregate: unsupported filter_op `${fop}`') }
		}
		lf = lf.filter(pred)
	}

	if gb_val := obj['group_by'] {
		keys := strict_string_array(gb_val, 'group_by', 1, 8)!
		agg_col := strict_string(obj['agg_column'] or {
			return error('vdl_filter_aggregate: `group_by` requires `agg_column`')
		}, 'agg_column')!
		agg_op_str := if ov := obj['agg_op'] {
			strict_string(ov, 'agg_op')!.to_lower()
		} else {
			'mean'
		}
		agg_op := match agg_op_str {
			'sum' { frame.AggOp.sum }
			'mean' { frame.AggOp.mean }
			'min' { frame.AggOp.min }
			'max' { frame.AggOp.max }
			'count' { frame.AggOp.count }
			'median' { frame.AggOp.median }
			'std' { frame.AggOp.std }
			else { return error('vdl_filter_aggregate: unsupported agg_op `${agg_op_str}`') }
		}
		lf = lf.group_by_agg(keys, [
			frame.AggSpec{
				column: agg_col
				op:     agg_op
			},
		])
	}

	lf = lf.limit(limit)
	plan_text := lf.explain()
	result_df := lf.collect()!

	mut rows_preview := []json.Any{}
	preview_n := if result_df.height() < 32 { result_df.height() } else { 32 }
	for r in 0 .. preview_n {
		mut row_obj := map[string]json.Any{}
		for col in result_df.columns {
			row_obj[col.name] = json.Any(col.get_as_string(r, 'null') or { '' })
		}
		rows_preview << json.Any(row_obj)
	}

	mut summary := summarize_dataframe(rel_path, format, result_df)
	summary['plan'] = json.Any(plan_text)
	summary['rows_preview'] = json.Any(rows_preview)
	return json.encode(summary)
}

// run_vdl_profile_sketches computes `approx_nunique` (HyperLogLog) and `approx_top_k` (SpaceSaving + CountMin) via `x.sketches`.
pub fn run_vdl_profile_sketches(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['values', 'path', 'column', 'format', 'top_k', 'hll_precision'])!

	top_k := if v := obj['top_k'] { strict_int(v, 'top_k')! } else { 10 }
	if top_k < 1 || top_k > 64 {
		return error('vdl_profile_sketches: top_k (${top_k}) must be in 1..64')
	}
	precision := if v := obj['hll_precision'] { strict_int(v, 'hll_precision')! } else { 10 }
	if precision < 4 || precision > 14 {
		return error('vdl_profile_sketches: hll_precision (${precision}) must be in 4..14')
	}

	mut items := []string{}
	mut source_label := 'inline'
	if vals_any := obj['values'] {
		items = strict_string_array(vals_any, 'values', 1, policy.max_query_rows)!
	} else if path_any := obj['path'] {
		rel_path := strict_string(path_any, 'path')!
		col_name := strict_string(obj['column'] or {
			return error('vdl_profile_sketches: `path` requires `column`')
		}, 'column')!
		fmt := if fv := obj['format'] { strict_string(fv, 'format')! } else { 'auto' }
		_, df := load_bounded_dataframe(rel_path, fmt, policy.max_query_rows, policy)!
		col := df.column(col_name)!
		source_label = '${rel_path}:${col_name}'
		for i in 0 .. col.len() {
			if !col.is_null(i) {
				items << col.get_as_string(i, '') or { '' }
			}
		}
	} else {
		return error('vdl_profile_sketches: pass either `values` or `path` + `column`')
	}

	mut hll := sketches.new_hyperloglog(precision, 42)!
	mut ss := sketches.new_space_saving(if top_k * 2 > 16 { top_k * 2 } else { 16 })!
	mut cm := sketches.new_countmin(256, 4, 42)!
	for item in items {
		hll.add(item)
		ss.add(item, 1)
		cm.add(item, 1)
	}

	top_entries := ss.top(top_k)
	mut top_json := []json.Any{cap: top_entries.len}
	for entry in top_entries {
		top_json << json.Any({
			'key':         json.Any(entry.key)
			'count':       json.Any(i64(entry.count))
			'cm_estimate': json.Any(i64(cm.estimate(entry.key)))
		})
	}

	return json.encode({
		'source':         json.Any(source_label)
		'total_items':    json.Any(items.len)
		'approx_nunique': json.Any(hll.count())
		'hll_precision':  json.Any(precision)
		'top_k':          json.Any(top_json)
	})
}
