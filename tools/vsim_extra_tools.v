module tools

import json2 as json
import vsim.control
import vsim.physics
import vsim.rl
import vsim.safety
import vsl.la

// run_vsim_robotics_rl runs bounded simulation-only robotics physics (`double_pendulum`, `planar_arm`), MPC, or CartPole RL + envelope verification under `simulation_only: true`.
pub fn run_vsim_robotics_rl(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['mode', 'steps', 'dt', 'episodes', 'horizon', 'theta1', 'theta2',
		'seed'])!

	mode := if v := obj['mode'] { strict_string(v, 'mode')!.to_lower() } else { 'double_pendulum' }
	seed := if v := obj['seed'] { u64(strict_int(v, 'seed')!) } else { u64(42) }

	// Hard safety invariant: hardware actuation is unconditionally disabled in Science MCP.
	if safety.hardware_opt_in_compiled() {
		return error('vsim_robotics_rl: hardware actuation build flag is forbidden in Science MCP')
	}

	match mode {
		'double_pendulum' {
			steps := if v := obj['steps'] { strict_int(v, 'steps')! } else { 50 }
			if steps < 1 || steps > policy.max_sim_steps {
				return error('vsim_robotics_rl: steps (${steps}) must be in 1..${policy.max_sim_steps}')
			}
			dt := if v := obj['dt'] { strict_f64(v, 'dt')! } else { 0.01 }
			if dt <= 0.0 || dt > 0.05 {
				return error('vsim_robotics_rl: dt (${dt}) must be in (0, 0.05]')
			}
			th1 := if v := obj['theta1'] { strict_f64(v, 'theta1')! } else { 0.4 }
			th2 := if v := obj['theta2'] { strict_f64(v, 'theta2')! } else { -0.2 }
			mut dp := physics.DoublePendulum{
				theta1: th1
				theta2: th2
			}
			e0 := dp.total_energy()
			for _ in 0 .. steps {
				dp.step(0.0, 0.0, dt, .rk4)!
			}
			e1 := dp.total_energy()
			return json.encode({
				'mode':               json.Any('double_pendulum')
				'simulation_only':    json.Any(true)
				'hardware_actuation': json.Any(false)
				'steps':              json.Any(steps)
				'dt':                 json.Any(dt)
				'initial_energy':     json.Any(e0)
				'final_energy':       json.Any(e1)
				'energy_drift':       json.Any(e1 - e0)
				'final_state':        json.Any(dp.state().map(json.Any(it)))
			})
		}
		'planar_arm' {
			steps := if v := obj['steps'] { strict_int(v, 'steps')! } else { 40 }
			if steps < 1 || steps > policy.max_sim_steps {
				return error('vsim_robotics_rl: steps (${steps}) must be in 1..${policy.max_sim_steps}')
			}
			dt := if v := obj['dt'] { strict_f64(v, 'dt')! } else { 0.01 }
			if dt <= 0.0 || dt > 0.05 {
				return error('vsim_robotics_rl: dt (${dt}) must be in (0, 0.05]')
			}
			q1 := if v := obj['theta1'] { strict_f64(v, 'theta1')! } else { 0.3 }
			q2 := if v := obj['theta2'] { strict_f64(v, 'theta2')! } else { 0.5 }
			mut arm := physics.Planar2LinkArm{
				q1: q1
				q2: q2
			}
			for _ in 0 .. steps {
				grav := arm.gravity_torque()
				arm.step(grav, dt, .rk4)!
			}
			elbow, ee := arm.forward_kinematics()
			return json.encode({
				'mode':               json.Any('planar_arm')
				'simulation_only':    json.Any(true)
				'hardware_actuation': json.Any(false)
				'steps':              json.Any(steps)
				'elbow_xy':           json.Any([json.Any(elbow.x), json.Any(elbow.y)])
				'end_effector_xy':    json.Any([json.Any(ee.x), json.Any(ee.y)])
				'total_energy':       json.Any(arm.total_energy())
				'final_state':        json.Any(arm.state().map(json.Any(it)))
			})
		}
		'mpc_cartpole' {
			horizon := if v := obj['horizon'] { strict_int(v, 'horizon')! } else { 10 }
			if horizon < 2 || horizon > 30 {
				return error('vsim_robotics_rl: horizon (${horizon}) must be in 2..30')
			}
			dt := if v := obj['dt'] { strict_f64(v, 'dt')! } else { 0.02 }
			if dt <= 0.0 || dt > 0.1 {
				return error('vsim_robotics_rl: dt (${dt}) must be in (0, 0.1]')
			}
			cp := physics.CartPole{
				theta: if v := obj['theta1'] { strict_f64(v, 'theta1')! } else { 0.08 }
			}
			a_d, b_d := cp.linearize_upright_discrete(dt)!
			q_mat := la.Matrix.deep2([
				[1.0, 0.0, 0.0, 0.0],
				[0.0, 0.5, 0.0, 0.0],
				[0.0, 0.0, 10.0, 0.0],
				[0.0, 0.0, 0.0, 1.0],
			])
			r_mat := la.Matrix.deep2([[0.1]])
			mut mpc := control.new_mpc(a_d, b_d, q_mat, r_mat, q_mat, control.MPCConfig{
				horizon:   horizon
				u_min:     [-15.0]
				u_max:     [15.0]
				max_iters: 60
			})!
			sol := mpc.solve(cp.state(), [0.0, 0.0, 0.0, 0.0])!
			first_u := if sol.u_sequence.len > 0 && sol.u_sequence[0].len > 0 {
				sol.u_sequence[0][0]
			} else {
				0.0
			}
			return json.encode({
				'mode':               json.Any('mpc_cartpole')
				'simulation_only':    json.Any(true)
				'hardware_actuation': json.Any(false)
				'horizon':            json.Any(horizon)
				'first_action':       json.Any(first_u)
				'optimal_cost':       json.Any(sol.cost)
				'iterations':         json.Any(sol.iterations)
				'final_state':        json.Any(cp.state().map(json.Any(it)))
			})
		}
		'rl_reinforce', 'rl_qlearning' {
			episodes := if v := obj['episodes'] { strict_int(v, 'episodes')! } else { 30 }
			if episodes < 20 || episodes > policy.max_rl_episodes {
				return error('vsim_robotics_rl: episodes (${episodes}) must be in 20..${policy.max_rl_episodes}')
			}
			steps := if v := obj['steps'] { strict_int(v, 'steps')! } else { 80 }
			if steps < 10 || steps > 400 {
				return error('vsim_robotics_rl: steps (${steps}) must be in 10..400')
			}
			rep := if mode == 'rl_qlearning' {
				_, r := rl.train_cartpole_qlearning(rl.QLearningConfig{
					seed:              seed
					episodes:          episodes
					max_episode_steps: steps
				})!
				r
			} else {
				_, r := rl.train_cartpole_reinforce(rl.ReinforceConfig{
					seed:              seed
					episodes:          episodes
					max_episode_steps: steps
				})!
				r
			}
			preview_n := if rep.episode_returns.len < 24 { rep.episode_returns.len } else { 24 }
			return json.encode({
				'mode':               json.Any(mode)
				'simulation_only':    json.Any(true)
				'hardware_actuation': json.Any(false)
				'episodes':           json.Any(episodes)
				'early_mean_return':  json.Any(rep.early_mean_return)
				'final_mean_return':  json.Any(rep.final_mean_return)
				'best_return':        json.Any(rep.best_return)
				'episode_rewards':    json.Any(rep.episode_returns[..preview_n].map(json.Any(it)))
			})
		}
		else {
			return error('vsim_robotics_rl: unsupported mode `${mode}` (expected double_pendulum, planar_arm, mpc_cartpole, rl_reinforce, or rl_qlearning)')
		}
	}
}
