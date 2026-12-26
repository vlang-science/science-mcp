module tools

import json2 as json
import math
import vsciml.neural_ode
import vsciml.pinn
import vsciml.sindy
import vsciml.uq

fn heat_sin_ic(x f64) f64 {
	return math.sin(math.pi * x)
}

// run_vsciml_heat_neural_ode runs a bounded 1D Heat PINN (`solve_heat_1d`) or Neural ODE forward+adjoint pass (`vsciml.neural_ode`).
pub fn run_vsciml_heat_neural_ode(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['mode', 'alpha', 't_end', 'epochs', 'n_collocation', 'hidden_dim',
		'y0', 'seed'])!

	mode := if v := obj['mode'] { strict_string(v, 'mode')!.to_lower() } else { 'heat_pinn' }
	seed := if v := obj['seed'] { u64(strict_int(v, 'seed')!) } else { u64(42) }

	match mode {
		'heat_pinn' {
			alpha := if v := obj['alpha'] { strict_f64(v, 'alpha')! } else { 0.1 }
			if alpha <= 0.0 || alpha > 10.0 {
				return error('vsciml_heat_neural_ode: alpha (${alpha}) must be in (0, 10]')
			}
			t_end := if v := obj['t_end'] { strict_f64(v, 't_end')! } else { 0.25 }
			if t_end <= 0.0 || t_end > 5.0 {
				return error('vsciml_heat_neural_ode: t_end (${t_end}) must be in (0, 5]')
			}
			max_ep := if policy.max_pinn_epochs < 200 { policy.max_pinn_epochs } else { 200 }
			epochs := if v := obj['epochs'] { strict_int(v, 'epochs')! } else { 40 }
			if epochs < 1 || epochs > max_ep {
				return error('vsciml_heat_neural_ode: epochs (${epochs}) must be in 1..${max_ep}')
			}
			n_coll := if v := obj['n_collocation'] { strict_int(v, 'n_collocation')! } else { 12 }
			if n_coll < 3 || n_coll > policy.max_pinn_collocation {
				return error('vsciml_heat_neural_ode: n_collocation (${n_coll}) must be in 3..${policy.max_pinn_collocation}')
			}
			hidden := if v := obj['hidden_dim'] { strict_int(v, 'hidden_dim')! } else { 8 }
			if hidden < 4 || hidden > policy.max_pinn_hidden_dim {
				return error('vsciml_heat_neural_ode: hidden_dim (${hidden}) must be in 4..${policy.max_pinn_hidden_dim}')
			}
			cfg := pinn.PinnConfig{
				hidden_dims:   [hidden, hidden]
				activation:    .tanh
				n_collocation: n_coll
				bc_weight:     20.0
				learning_rate: 0.02
				epochs:        epochs
				optimizer:     .adam
				seed:          seed
			}
			model, res := pinn.solve_heat_1d(alpha, t_end, heat_sin_ic, 0.0, 0.0, cfg)!
			coords := [
				[0.0, t_end],
				[0.25, t_end],
				[0.5, t_end],
				[0.75, t_end],
				[1.0, t_end],
			]
			preds := model.predict(coords)!
			return json.encode({
				'mode':          json.Any('heat_pinn')
				'alpha':         json.Any(alpha)
				't_end':         json.Any(t_end)
				'epochs_run':    json.Any(res.epochs_run)
				'final_loss':    json.Any(res.final_loss)
				'pde_loss':      json.Any(res.pde_loss)
				'bc_loss':       json.Any(res.bc_loss)
				'sample_u_pred': json.Any(preds.map(json.Any(it)))
			})
		}
		'neural_ode' {
			y0 := if v := obj['y0'] { strict_f64_array(v, 'y0', 1, 4)! } else { [1.0, 0.0] }
			t_end := if v := obj['t_end'] { strict_f64(v, 't_end')! } else { 1.0 }
			if t_end <= 0.0 || t_end > 10.0 {
				return error('vsciml_heat_neural_ode: t_end (${t_end}) must be in (0, 10]')
			}
			hidden := if v := obj['hidden_dim'] { strict_int(v, 'hidden_dim')! } else { 6 }
			if hidden < 2 || hidden > 32 {
				return error('vsciml_heat_neural_ode: hidden_dim (${hidden}) must be in 2..32')
			}
			node := neural_ode.new_neural_ode(
				state_dim:  y0.len
				hidden_dim: hidden
				seed:       seed
			)!
			traj := node.forward(y0, 0.0, t_end, [0.0, t_end * 0.5, t_end])!
			dloss := []f64{len: y0.len, init: 1.0}
			sens := node.adjoint_gradients(y0, 0.0, t_end, dloss)!
			mut grad_norm_sq := 0.0
			for g in sens.grad_theta {
				grad_norm_sq += g * g
			}
			return json.encode({
				'mode':            json.Any('neural_ode')
				'state_dim':       json.Any(y0.len)
				'param_count':     json.Any(node.param_count())
				't_final':         json.Any(traj.t_final)
				'final_state':     json.Any(traj.y_final.map(json.Any(it)))
				'n_steps':         json.Any(traj.n_steps)
				'grad_y0':         json.Any(sens.grad_y0.map(json.Any(it)))
				'grad_theta_norm': json.Any(math.sqrt(grad_norm_sq))
			})
		}
		else {
			return error('vsciml_heat_neural_ode: unsupported mode `${mode}` (expected heat_pinn or neural_ode)')
		}
	}
}

// run_vsciml_sindy_uq runs sparse equation discovery (`vsciml.sindy`) or Bayesian Laplace UQ (`vsciml.uq`).
pub fn run_vsciml_sindy_uq(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['mode', 'times', 'states', 'poly_order', 'threshold', 'xs', 'ys',
		'query_xs', 'basis_degree', 'noise_std'])!

	mode := if v := obj['mode'] { strict_string(v, 'mode')!.to_lower() } else { 'sindy' }
	match mode {
		'sindy' {
			times_v := obj['times'] or {
				return error('vsciml_sindy_uq: mode `sindy` requires `times`')
			}
			states_v := obj['states'] or {
				return error('vsciml_sindy_uq: mode `sindy` requires `states`')
			}
			times := strict_f64_array(times_v, 'times', 5, 500)!
			states := strict_matrix_f64(states_v, 'states', 500, 6)!
			if states.len != times.len {
				return error('vsciml_sindy_uq: `states` rows (${states.len}) must equal `times` length (${times.len})')
			}
			poly_order := if v := obj['poly_order'] { strict_int(v, 'poly_order')! } else { 2 }
			if poly_order < 1 || poly_order > 4 {
				return error('vsciml_sindy_uq: poly_order (${poly_order}) must be in 1..4')
			}
			threshold := if v := obj['threshold'] { strict_f64(v, 'threshold')! } else { 0.05 }
			if threshold < 0.0 {
				return error('vsciml_sindy_uq: threshold must be non-negative')
			}
			dx := sindy.estimate_derivatives(times, states)!
			model := sindy.fit_stlsq(states, dx, sindy.LibraryConfig{
				poly_order:   poly_order
				include_bias: true
			}, sindy.SindyConfig{
				threshold: threshold
				max_iter:  15
			})!
			eqs := model.equations()
			return json.encode({
				'mode':         json.Any('sindy')
				'state_dim':    json.Any(model.state_dim)
				'active_terms': json.Any(model.active_count())
				'equations':    json.Any(eqs.map(json.Any(it)))
			})
		}
		'laplace_uq' {
			xs := strict_f64_array(obj['xs'] or {
				return error('vsciml_sindy_uq: mode `laplace_uq` requires `xs`')
			}, 'xs', 4, 500)!
			ys := strict_f64_array(obj['ys'] or {
				return error('vsciml_sindy_uq: mode `laplace_uq` requires `ys`')
			}, 'ys', 4, 500)!
			if xs.len != ys.len {
				return error('vsciml_sindy_uq: `xs` and `ys` must have equal length')
			}
			query_xs := if qv := obj['query_xs'] {
				strict_f64_array(qv, 'query_xs', 1, 100)!
			} else {
				xs.clone()
			}
			deg := if v := obj['basis_degree'] { strict_int(v, 'basis_degree')! } else { 3 }
			if deg < 1 || deg > 8 {
				return error('vsciml_sindy_uq: basis_degree (${deg}) must be in 1..8')
			}
			noise_std := if v := obj['noise_std'] { strict_f64(v, 'noise_std')! } else { 0.1 }
			if noise_std <= 0.0 {
				return error('vsciml_sindy_uq: noise_std must be positive')
			}
			post := uq.fit_laplace_1d(xs, ys, uq.LaplaceConfig{
				basis_degree: deg
				noise_std:    noise_std
			})!
			pred := post.predict(query_xs)!
			train_pred := post.predict(xs)!
			cal := uq.evaluate_calibration(ys, train_pred)!
			return json.encode({
				'mode':            json.Any('laplace_uq')
				'basis_degree':    json.Any(deg)
				'pred_mean':       json.Any(pred.mean.map(json.Any(it)))
				'pred_std':        json.Any(pred.std.map(json.Any(it)))
				'epistemic_std':   json.Any(pred.epistemic_std.map(json.Any(it)))
				'train_rmse':      json.Any(cal.rmse)
				'coverage_1sigma': json.Any(cal.coverage_1sigma)
				'coverage_2sigma': json.Any(cal.coverage_2sigma)
				'mean_nll':        json.Any(cal.mean_nll)
			})
		}
		else {
			return error('vsciml_sindy_uq: unsupported mode `${mode}` (expected sindy or laplace_uq)')
		}
	}
}
