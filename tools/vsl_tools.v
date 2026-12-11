module tools

import json2 as json
import math
import vsl.la
import vsl.ode

// run_vsl_solve_linear solves bounded dense linear system `A * x = b` via `vsl.la.den_solve`.
pub fn run_vsl_solve_linear(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['a', 'b'])!
	a_val := obj['a'] or { return error('vsl_solve_linear: missing required field `a`') }
	b_val := obj['b'] or { return error('vsl_solve_linear: missing required field `b`') }

	a_rows_raw := strict_array(a_val, 'a')!
	b_raw := strict_array(b_val, 'b')!

	n := a_rows_raw.len
	if n == 0 || n > policy.max_matrix_dim {
		return error('vsl_solve_linear: matrix dimension N=${n} must be in 1..${policy.max_matrix_dim}')
	}
	if b_raw.len != n {
		return error('vsl_solve_linear: vector `b` length (${b_raw.len}) must equal matrix dimension (${n})')
	}

	mut a_data := [][]f64{len: n}
	for i in 0 .. n {
		row_any := a_rows_raw[i]
		row_arr := strict_array(row_any, 'a[${i}]')!
		if row_arr.len != n {
			return error('vsl_solve_linear: matrix `a` must be square (${n}x${n}), row ${i} has length ${row_arr.len}')
		}
		mut row := []f64{len: n}
		for j in 0 .. n {
			row[j] = strict_f64(row_arr[j], 'a[${i}][${j}]')!
		}
		a_data[i] = row
	}

	mut b_vec := []f64{len: n}
	for i in 0 .. n {
		b_vec[i] = strict_f64(b_raw[i], 'b[${i}]')!
	}

	mat := la.Matrix.deep2(a_data)
	mut x := []f64{len: n}
	la.den_solve(mut x, mat, b_vec, true)

	mut max_residual := 0.0
	for i in 0 .. n {
		if !math.is_finite(x[i]) {
			return error('vsl_solve_linear: singular or ill-conditioned matrix produced non-finite solution')
		}
		mut row_dot := 0.0
		for j in 0 .. n {
			row_dot += a_data[i][j] * x[j]
		}
		diff := math.abs(row_dot - b_vec[i])
		if !math.is_finite(diff) {
			return error('vsl_solve_linear: non-finite residual')
		}
		if diff > max_residual {
			max_residual = diff
		}
	}

	return json.encode({
		'dimension':        json.Any(n)
		'x':                json.Any(x.map(json.Any(it)))
		'max_residual_inf': json.Any(max_residual)
		'backend':          json.Any('vsl.la.den_solve (CPU)')
	})
}

// run_vsl_ode_rk45 integrates a bounded built-in ODE system with Dormand-Prince RK45 (`vsl.ode.solve_rk45`).
pub fn run_vsl_ode_rk45(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['system', 'y0', 't_start', 't_end', 'params', 'max_steps'])!

	sys_val := obj['system'] or { return error('vsl_ode_rk45: missing required field `system`') }
	system := strict_string(sys_val, 'system')!
	if system !in ['harmonic', 'damped', 'exponential'] {
		return error('vsl_ode_rk45: unsupported system `${system}` (expected harmonic, damped, or exponential)')
	}

	y0_val := obj['y0'] or { return error('vsl_ode_rk45: missing required field `y0`') }
	y0_arr := strict_array(y0_val, 'y0')!
	if y0_arr.len == 0 || y0_arr.len > 8 {
		return error('vsl_ode_rk45: `y0` length (${y0_arr.len}) must be in 1..8')
	}
	mut y0 := []f64{len: y0_arr.len}
	for i, v in y0_arr {
		y0[i] = strict_f64(v, 'y0[${i}]')!
	}

	t_start := if v := obj['t_start'] { strict_f64(v, 't_start')! } else { 0.0 }
	t_end_val := obj['t_end'] or { return error('vsl_ode_rk45: missing required field `t_end`') }
	t_end := strict_f64(t_end_val, 't_end')!
	if t_end <= t_start || t_end - t_start > 1000.0 {
		return error('vsl_ode_rk45: interval (t_end - t_start) must be in (0, 1000]')
	}

	max_steps := if v := obj['max_steps'] {
		strict_int(v, 'max_steps')!
	} else {
		1000
	}
	if max_steps < 1 || max_steps > policy.max_ode_steps {
		return error('vsl_ode_rk45: max_steps (${max_steps}) must be in 1..${policy.max_ode_steps}')
	}

	mut fn_params := []f64{}
	if p_val := obj['params'] {
		match p_val {
			[]json.Any {
				if p_val.len > 8 {
					return error('vsl_ode_rk45: `params` length must be <= 8')
				}
				for i, pv in p_val {
					fn_params << strict_f64(pv, 'params[${i}]')!
				}
			}
			else {
				return error('vsl_ode_rk45: `params` must be an array of numbers')
			}
		}
	}

	if system in ['harmonic', 'damped'] && y0.len != 2 {
		return error('vsl_ode_rk45: system `${system}` requires y0 length 2 ([x, v])')
	}

	res := match system {
		'harmonic' {
			omega := if fn_params.len >= 1 { fn_params[0] } else { 1.0 }
			ode.solve_rk45(fn [omega] (_ f64, y []f64, _ []f64) []f64 {
				return [y[1], -omega * omega * y[0]]
			},
				t_start:       t_start
				t_end:         t_end
				initial_state: y0
				max_steps:     max_steps
			)!
		}
		'damped' {
			omega := if fn_params.len >= 1 { fn_params[0] } else { 1.0 }
			zeta := if fn_params.len >= 2 { fn_params[1] } else { 0.1 }
			ode.solve_rk45(fn [omega, zeta] (_ f64, y []f64, _ []f64) []f64 {
				return [y[1], -2.0 * zeta * omega * y[1] - omega * omega * y[0]]
			},
				t_start:       t_start
				t_end:         t_end
				initial_state: y0
				max_steps:     max_steps
			)!
		}
		else {
			rate := if fn_params.len >= 1 { fn_params[0] } else { -1.0 }
			ode.solve_rk45(fn [rate] (_ f64, y []f64, _ []f64) []f64 {
				mut dy := []f64{len: y.len}
				for i in 0 .. y.len {
					dy[i] = rate * y[i]
				}
				return dy
			},
				t_start:       t_start
				t_end:         t_end
				initial_state: y0
				max_steps:     max_steps
			)!
		}
	}

	return json.encode({
		'system':     json.Any(system)
		'status':     json.Any(res.status.str())
		't_final':    json.Any(res.t)
		'state':      json.Any(res.state.map(json.Any(it)))
		'n_steps':    json.Any(res.n_steps)
		'n_accepted': json.Any(res.n_accepted)
		'n_calls':    json.Any(res.n_calls)
	})
}
