module tools

import json2 as json
import os
import vdl.frame
import vdl.io.codecs as vdlio

// run_vdl_query_summary performs read-only bounded schema and summary inspection on a CSV or JSONL file inside `policy.workspace_root`.
pub fn run_vdl_query_summary(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['path', 'format', 'limit_rows'])!

	path_val := obj['path'] or { return error('vdl_query_summary: missing required field `path`') }
	rel_path := strict_string(path_val, 'path')!
	safe_path := validate_workspace_path(policy.workspace_root, rel_path)!

	mut format := 'auto'
	if fmt_val := obj['format'] {
		format = strict_string(fmt_val, 'format')!.to_lower()
		if format !in ['auto', 'csv', 'jsonl'] {
			return error('vdl_query_summary: unsupported format `${format}` (expected auto, csv, or jsonl)')
		}
	}
	if format == 'auto' {
		lower := safe_path.to_lower()
		if lower.ends_with('.jsonl') || lower.ends_with('.ndjson') {
			format = 'jsonl'
		} else if lower.ends_with('.csv') {
			format = 'csv'
		} else {
			return error('vdl_query_summary: cannot infer format for `${rel_path}` (pass format=csv|jsonl)')
		}
	}

	limit_rows := if lv := obj['limit_rows'] {
		strict_int(lv, 'limit_rows')!
	} else {
		policy.max_query_rows
	}
	if limit_rows < 1 || limit_rows > policy.max_query_rows {
		return error('vdl_query_summary: limit_rows (${limit_rows}) must be in 1..${policy.max_query_rows}')
	}

	file_size := os.file_size(safe_path)
	if file_size > u64(policy.max_csv_bytes) {
		return error('vdl_query_summary: file size (${file_size} B) exceeds max_csv_bytes (${policy.max_csv_bytes} B)')
	}

	df := match format {
		'jsonl' {
			vdlio.read_jsonl(safe_path, max_bytes: policy.max_csv_bytes, max_rows: limit_rows)!
		}
		else {
			vdlio.read_csv(safe_path, max_bytes: policy.max_csv_bytes, max_rows: limit_rows)!
		}
	}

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
