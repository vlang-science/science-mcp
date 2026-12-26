module tools

import json2 as json
import math
import vtl
import vtl.autograd
import vtl.la as vtl_la

// run_vtl_tensor_stats computes bounded tensor statistics, SVD, covariance, or matmul via `vtl` and `vtl.la`.
pub fn run_vtl_tensor_stats(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['operation', 'matrix', 'rhs'])!

	op := if v := obj['operation'] { strict_string(v, 'operation')!.to_lower() } else { 'svd' }
	if op !in ['svd', 'covariance', 'correlation', 'matmul'] {
		return error('vtl_tensor_stats: unsupported operation `${op}` (expected svd, covariance, correlation, or matmul)')
	}
	mat_val := obj['matrix'] or { return error('vtl_tensor_stats: missing required field `matrix`') }
	mat_data := strict_matrix_f64(mat_val, 'matrix', 64, 64)!
	rows := mat_data.len
	cols := mat_data[0].len
	if rows * cols > policy.max_tensor_elems {
		return error('vtl_tensor_stats: tensor element count (${rows * cols}) exceeds max_tensor_elems (${policy.max_tensor_elems})')
	}

	t := vtl.from_2d(mat_data)!
	mut sum := 0.0
	mut sq_sum := 0.0
	for i in 0 .. t.size {
		v := t.get_nth(i)
		sum += v
		sq_sum += v * v
	}
	mean := sum / f64(t.size)
	frobenius := math.sqrt(sq_sum)

	match op {
		'svd' {
			_, s, _ := vtl_la.svd(t, full_matrices: false)!
			mut svals := []f64{cap: s.size}
			for i in 0 .. s.size {
				svals << s.get_nth(i)
			}
			cond_est := if svals.len > 0 && svals[svals.len - 1] > 1e-15 {
				svals[0] / svals[svals.len - 1]
			} else {
				0.0
			}
			return json.encode({
				'operation':        json.Any('svd')
				'shape':            json.Any([json.Any(rows), json.Any(cols)])
				'mean':             json.Any(mean)
				'frobenius_norm':   json.Any(frobenius)
				'singular_values':  json.Any(svals.map(json.Any(it)))
				'condition_number': json.Any(cond_est)
			})
		}
		'covariance', 'correlation' {
			if rows < 2 {
				return error('vtl_tensor_stats: `${op}` requires at least 2 rows')
			}
			res_t := if op == 'covariance' {
				vtl_la.covariance_matrix(t, false, 1)!
			} else {
				vtl_la.correlation_matrix(t, false)!
			}
			out_rows := res_t.shape[0]
			out_cols := res_t.shape[1]
			mut grid := []json.Any{cap: out_rows}
			for r in 0 .. out_rows {
				mut row := []json.Any{cap: out_cols}
				for c in 0 .. out_cols {
					row << json.Any(res_t.get([r, c]))
				}
				grid << json.Any(row)
			}
			return json.encode({
				'operation': json.Any(op)
				'shape':     json.Any([json.Any(out_rows), json.Any(out_cols)])
				'matrix':    json.Any(grid)
			})
		}
		else {
			rhs_val := obj['rhs'] or { return error('vtl_tensor_stats: `matmul` requires `rhs` matrix') }
			rhs_data := strict_matrix_f64(rhs_val, 'rhs', 64, 64)!
			if rhs_data.len != cols {
				return error('vtl_tensor_stats: incompatible matmul shapes (${rows}x${cols} and ${rhs_data.len}x${rhs_data[0].len})')
			}
			rhs_t := vtl.from_2d(rhs_data)!
			prod := vtl_la.multi_dot([t, rhs_t])!
			out_r := prod.shape[0]
			out_c := prod.shape[1]
			mut grid := []json.Any{cap: out_r}
			for r in 0 .. out_r {
				mut row := []json.Any{cap: out_c}
				for c in 0 .. out_c {
					row << json.Any(prod.get([r, c]))
				}
				grid << json.Any(row)
			}
			return json.encode({
				'operation': json.Any('matmul')
				'shape':     json.Any([json.Any(out_r), json.Any(out_c)])
				'result':    json.Any(grid)
			})
		}
	}
}

// run_vtl_autograd_check verifies analytical vs finite-difference gradients via `vtl.autograd.grad_check`.
pub fn run_vtl_autograd_check(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['expression', 'values', 'eps', 'tolerance'])!

	expr := if v := obj['expression'] {
		strict_string(v, 'expression')!.to_lower()
	} else {
		'quadratic'
	}
	if expr !in ['quadratic', 'cubic_sum', 'weighted_squares'] {
		return error('vtl_autograd_check: unsupported expression `${expr}` (expected quadratic, cubic_sum, or weighted_squares)')
	}
	vals_any := obj['values'] or {
		return error('vtl_autograd_check: missing required field `values`')
	}
	vals := strict_f64_array(vals_any, 'values', 1, 32)!
	eps := if v := obj['eps'] { strict_f64(v, 'eps')! } else { 1e-5 }
	tol := if v := obj['tolerance'] { strict_f64(v, 'tolerance')! } else { 1e-4 }
	if eps <= 0.0 || tol <= 0.0 {
		return error('vtl_autograd_check: eps and tolerance must be positive')
	}

	ctx := autograd.ctx[f64]()
	input_t := vtl.from_array(vals, [vals.len])!
	mut x := ctx.variable(input_t)

	forward_fn := fn [expr] (v &autograd.Variable[f64]) !&autograd.Variable[f64] {
		match expr {
			'cubic_sum' {
				sq := v.multiply(v)!
				return sq.multiply(v)!
			}
			'weighted_squares' {
				sq := v.multiply(v)!
				mut weights := []f64{len: v.value.size}
				for i in 0 .. v.value.size {
					weights[i] = f64(i + 1)
				}
				w_t := vtl.from_array(weights, v.value.shape)!
				w_var := v.context.variable(w_t, requires_grad: false)
				return sq.multiply(w_var)!
			}
			else {
				return v.multiply(v)!
			}
		}
	}

	passed := autograd.grad_check(mut x, forward_fn, eps, tol)!
	mut analytical := []f64{cap: x.grad.size}
	for i in 0 .. x.grad.size {
		analytical << x.grad.get_nth(i)
	}

	return json.encode({
		'expression':      json.Any(expr)
		'passed':          json.Any(passed)
		'eps':             json.Any(eps)
		'tolerance':       json.Any(tol)
		'analytical_grad': json.Any(analytical.map(json.Any(it)))
	})
}

// run_vtl_layer_analyzer computes parameter counts, FLOPs, and dtype memory budgets for a bounded layer stack.
pub fn run_vtl_layer_analyzer(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['layers', 'batch_size', 'dtype'])!

	layers_val := obj['layers'] or {
		return error('vtl_layer_analyzer: missing required field `layers`')
	}
	layers_arr := strict_array(layers_val, 'layers')!
	if layers_arr.len == 0 || layers_arr.len > 64 {
		return error('vtl_layer_analyzer: `layers` count (${layers_arr.len}) must be in 1..64')
	}
	batch := if v := obj['batch_size'] { strict_int(v, 'batch_size')! } else { 1 }
	if batch < 1 || batch > 1024 {
		return error('vtl_layer_analyzer: batch_size (${batch}) must be in 1..1024')
	}
	dtype := if v := obj['dtype'] { strict_string(v, 'dtype')!.to_lower() } else { 'f32' }
	bytes_per_elem := match dtype {
		'f64' { 8.0 }
		'f32' { 4.0 }
		'f16', 'bf16' { 2.0 }
		'q8_0' { 1.0625 }
		'q4_k_m' { 0.5625 }
		else { return error('vtl_layer_analyzer: unsupported dtype `${dtype}`') }
	}

	mut total_params := i64(0)
	mut total_flops := i64(0)
	mut reports := []json.Any{cap: layers_arr.len}
	mut layer_flops := []json.Any{cap: layers_arr.len}

	for idx, raw_layer in layers_arr {
		lm := strict_object(raw_layer, 'layers[${idx}]')!
		kind := strict_string(lm['type'] or {
			return error('vtl_layer_analyzer: layers[${idx}] missing `type`')
		}, 'layers[${idx}].type')!.to_lower()
		mut params := i64(0)
		mut flops := i64(0)
		mut out_shape := ''
		match kind {
			'linear' {
				in_f := strict_int(lm['in_features'] or {
					return error('vtl_layer_analyzer: linear layer missing `in_features`')
				}, 'in_features')!
				out_f := strict_int(lm['out_features'] or {
					return error('vtl_layer_analyzer: linear layer missing `out_features`')
				}, 'out_features')!
				if in_f <= 0 || out_f <= 0 {
					return error('vtl_layer_analyzer: linear dimensions must be positive')
				}
				params = i64(in_f) * i64(out_f) + i64(out_f)
				flops = i64(2) * i64(batch) * i64(in_f) * i64(out_f)
				out_shape = '[${batch}, ${out_f}]'
			}
			'conv2d' {
				in_c := strict_int(lm['in_channels'] or {
					return error('vtl_layer_analyzer: conv2d missing `in_channels`')
				}, 'in_channels')!
				out_c := strict_int(lm['out_channels'] or {
					return error('vtl_layer_analyzer: conv2d missing `out_channels`')
				}, 'out_channels')!
				k := if kv := lm['kernel_size'] { strict_int(kv, 'kernel_size')! } else { 3 }
				h := if hv := lm['height'] { strict_int(hv, 'height')! } else { 32 }
				w := if wv := lm['width'] { strict_int(wv, 'width')! } else { 32 }
				if in_c <= 0 || out_c <= 0 || k <= 0 || h <= 0 || w <= 0 {
					return error('vtl_layer_analyzer: conv2d dimensions must be positive')
				}
				params = i64(out_c) * i64(in_c) * i64(k) * i64(k) + i64(out_c)
				flops = i64(2) * i64(batch) * i64(out_c) * i64(h) * i64(w) * i64(in_c) * i64(k) * i64(k)
				out_shape = '[${batch}, ${out_c}, ${h}, ${w}]'
			}
			'attention' {
				d_model := strict_int(lm['d_model'] or {
					return error('vtl_layer_analyzer: attention missing `d_model`')
				}, 'd_model')!
				seq_len := if sv := lm['seq_len'] { strict_int(sv, 'seq_len')! } else { 128 }
				if d_model <= 0 || seq_len <= 0 {
					return error('vtl_layer_analyzer: attention dimensions must be positive')
				}
				params = i64(4) * i64(d_model) * i64(d_model)
				flops = i64(batch) * (i64(8) * i64(seq_len) * i64(d_model) * i64(d_model) +
					i64(4) * i64(seq_len) * i64(seq_len) * i64(d_model))
				out_shape = '[${batch}, ${seq_len}, ${d_model}]'
			}
			else {
				return error('vtl_layer_analyzer: unsupported layer type `${kind}` (expected linear, conv2d, or attention)')
			}
		}
		total_params += params
		total_flops += flops
		layer_flops << json.Any(f64(flops))
		reports << json.Any({
			'index':     json.Any(idx)
			'type':      json.Any(kind)
			'params':    json.Any(params)
			'flops':     json.Any(flops)
			'out_shape': json.Any(out_shape)
		})
	}

	param_mib := (f64(total_params) * bytes_per_elem) / (1024.0 * 1024.0)
	return json.encode({
		'dtype':            json.Any(dtype)
		'batch_size':       json.Any(batch)
		'total_params':     json.Any(total_params)
		'total_flops':      json.Any(total_flops)
		'param_memory_mib': json.Any(param_mib)
		'layer_flops':      json.Any(layer_flops)
		'layers':           json.Any(reports)
	})
}
