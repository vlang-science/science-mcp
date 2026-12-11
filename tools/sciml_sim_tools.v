module tools

import json2 as json
import math
import science_mcp.resources
import vsciml.pinn
import vsim.control
import vsim.physics
import vsim.safety

fn poisson_sin_rhs(x f64) f64 {
	return math.pi * math.pi * math.sin(math.pi * x)
}

fn poisson_const_rhs(_ f64) f64 {
	return 2.0
}

// run_vsciml_pinn_1d trains a bounded 1D Poisson PINN via `vsciml.pinn.solve_poisson_1d`.
pub fn run_vsciml_pinn_1d(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['rhs_mode', 'bc_left', 'bc_right', 'epochs', 'n_collocation', 'hidden_dim',
		'seed'])!

	rhs_mode := if rv := obj['rhs_mode'] {
		strict_string(rv, 'rhs_mode')!.to_lower()
	} else {
		'sin_pi'
	}
	if rhs_mode !in ['sin_pi', 'constant'] {
		return error('vsciml_pinn_1d: unsupported rhs_mode `${rhs_mode}` (expected sin_pi or constant)')
	}

	bc_left := if v := obj['bc_left'] { strict_f64(v, 'bc_left')! } else { 0.0 }
	bc_right := if v := obj['bc_right'] { strict_f64(v, 'bc_right')! } else { 0.0 }

	epochs := if v := obj['epochs'] { strict_int(v, 'epochs')! } else { 100 }
	if epochs < 1 || epochs > policy.max_pinn_epochs {
		return error('vsciml_pinn_1d: epochs (${epochs}) must be in 1..${policy.max_pinn_epochs}')
	}

	n_collocation := if v := obj['n_collocation'] {
		strict_int(v, 'n_collocation')!
	} else {
		16
	}
	if n_collocation < 3 || n_collocation > policy.max_pinn_collocation {
		return error('vsciml_pinn_1d: n_collocation (${n_collocation}) must be in 3..${policy.max_pinn_collocation}')
	}

	hidden_dim := if v := obj['hidden_dim'] { strict_int(v, 'hidden_dim')! } else { 12 }
	if hidden_dim < 4 || hidden_dim > policy.max_pinn_hidden_dim {
		return error('vsciml_pinn_1d: hidden_dim (${hidden_dim}) must be in 4..${policy.max_pinn_hidden_dim}')
	}

	seed := if v := obj['seed'] { u64(strict_int(v, 'seed')!) } else { u64(42) }

	cfg := pinn.PinnConfig{
		hidden_dims:   [hidden_dim, hidden_dim]
		activation:    .tanh
		n_collocation: n_collocation
		bc_weight:     25.0
		learning_rate: 0.02
		epochs:        epochs
		optimizer:     .adam
		seed:          seed
	}
	rhs_fn := if rhs_mode == 'constant' { poisson_const_rhs } else { poisson_sin_rhs }
	model, res := pinn.solve_poisson_1d(rhs_fn, 0.0, 1.0, bc_left, bc_right, cfg)!
	sample_xs := [0.0, 0.25, 0.5, 0.75, 1.0]
	preds := model.predict_1d(sample_xs)!

	return json.encode({
		'rhs_mode':      json.Any(rhs_mode)
		'epochs_run':    json.Any(res.epochs_run)
		'final_loss':    json.Any(res.final_loss)
		'pde_loss':      json.Any(res.pde_loss)
		'bc_loss':       json.Any(res.bc_loss)
		'sample_x':      json.Any(sample_xs.map(json.Any(it)))
		'sample_u_pred': json.Any(preds.map(json.Any(it)))
	})
}

// run_vsim_step_sim runs a bounded simulation-only CartPole + PID closed-loop rollout via `vsim`.
pub fn run_vsim_step_sim(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['steps', 'dt', 'kp', 'ki', 'kd', 'init_theta'])!

	steps := if v := obj['steps'] { strict_int(v, 'steps')! } else { 50 }
	if steps < 1 || steps > policy.max_sim_steps {
		return error('vsim_step_sim: steps (${steps}) must be in 1..${policy.max_sim_steps}')
	}

	dt := if v := obj['dt'] { strict_f64(v, 'dt')! } else { 0.02 }
	if dt <= 0.0 || dt > 0.1 {
		return error('vsim_step_sim: dt (${dt}) must be in (0, 0.1]')
	}

	kp := if v := obj['kp'] { strict_f64(v, 'kp')! } else { 35.0 }
	ki := if v := obj['ki'] { strict_f64(v, 'ki')! } else { 0.0 }
	kd := if v := obj['kd'] { strict_f64(v, 'kd')! } else { 6.0 }
	init_theta := if v := obj['init_theta'] { strict_f64(v, 'init_theta')! } else { 0.08 }
	if math.abs(init_theta) > 1.0 {
		return error('vsim_step_sim: init_theta (${init_theta}) must satisfy |init_theta| <= 1.0 rad')
	}

	mut pid := control.new_pid(
		kp:         kp
		ki:         ki
		kd:         kd
		dt:         dt
		output_min: -20.0
		output_max: 20.0
	)!
	mut interlock := safety.new_safety_interlock(safety.SafetyLimits{
		pos_min:      [-5.0, -1.5]
		pos_max:      [5.0, 1.5]
		vel_max:      [15.0, 15.0]
		torque_max:   [20.0]
		clamp_torque: true
	})!

	mut cp := physics.CartPole{
		theta: init_theta
	}
	mut max_abs_theta := math.abs(cp.theta)
	for _ in 0 .. steps {
		raw_force := -pid.update(0.0, cp.theta)!
		safe_cmd := interlock.check_simulation_step([cp.x, cp.theta], [cp.x_dot, cp.theta_dot],
			[raw_force])!
		cp.step(safe_cmd[0], dt, .rk4)!
		abs_th := math.abs(cp.theta)
		if abs_th > max_abs_theta {
			max_abs_theta = abs_th
		}
	}

	return json.encode({
		'deployment_mode':    json.Any('simulation_only')
		'hardware_actuation': json.Any(false)
		'steps':              json.Any(steps)
		'dt':                 json.Any(dt)
		't_final':            json.Any(cp.t)
		'final_state':        json.Any(cp.state().map(json.Any(it)))
		'max_abs_theta':      json.Any(max_abs_theta)
		'total_energy':       json.Any(cp.total_energy())
	})
}

// run_ecosystem_version_check reports installed `v.mod` versions, compute maturity tiers, and `vpqc` gate status.
pub fn run_ecosystem_version_check(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['include_unverified_backends'])!
	if uv := obj['include_unverified_backends'] {
		match uv {
			bool {}
			else {
				return error('ecosystem_version_check: `include_unverified_backends` must be a boolean')
			}
		}
	}
	roots := if policy.vmodules_roots.len > 0 {
		policy.vmodules_roots
	} else {
		resources.default_vmodules_roots()
	}
	return resources.ecosystem_matrix_json(roots)
}
