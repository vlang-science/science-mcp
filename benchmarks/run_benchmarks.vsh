#!/usr/bin/env -S v run

// Run Science MCP -prod single-core benchmark with pure-V json2 micro-baseline.
import json2
import os
import time

struct RpcSchema {
	@type string @[json: 'type']
}

struct RpcTool {
	name         string
	input_schema RpcSchema @[json: 'inputSchema']
}

struct RpcToolsResult {
	tools []RpcTool
}

struct RpcToolsResponse {
	jsonrpc string
	id      int
	result  RpcToolsResult
}

struct RpcRequest {
	jsonrpc string
	id      int
	method  string
}

fn run_process(exe string, args []string, cwd string, extra_env map[string]string, capture bool) !(int, string) {
	mut p := os.new_process(exe)
	p.set_args(args)
	if cwd.len > 0 {
		p.set_work_folder(cwd)
	}
	if extra_env.len > 0 {
		mut env_map := os.environ()
		for k, v in extra_env {
			env_map[k] = v
		}
		p.set_environment(env_map)
	}
	if capture {
		p.set_redirect_stdio()
	}
	p.run()
	mut out := ''
	if capture {
		out = p.stdout_slurp()
		err_out := p.stderr_slurp()
		if err_out.len > 0 {
			eprint(err_out)
		}
	}
	p.wait()
	code := p.code
	p.close()
	return code, out
}

fn run_v_json2_baseline(iters int) f64 {
	tool_names := [
		'vsl_solve_linear',
		'vsl_ode_rk45',
		'vdl_query_summary',
		'vql_simulate_circuit',
		'vsciml_pinn_1d',
		'vsim_step_sim',
		'ecosystem_version_check',
	]
	mut tools := []RpcTool{cap: tool_names.len}
	for name in tool_names {
		tools << RpcTool{
			name:         name
			input_schema: RpcSchema{
				@type: 'object'
			}
		}
	}
	sample_tools := RpcToolsResponse{
		jsonrpc: '2.0'
		id:      1
		result:  RpcToolsResult{
			tools: tools
		}
	}
	req_raw := '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}'
	for _ in 0 .. 10 {
		_ = json2.encode(sample_tools)
		_ = json2.decode[RpcRequest](req_raw) or { panic(err) }
	}
	sw := time.new_stopwatch()
	for _ in 0 .. iters {
		msg := json2.decode[RpcRequest](req_raw) or { panic(err) }
		if msg.method == 'tools/list' {
			_ = json2.encode(sample_tools)
		}
	}
	return (f64(sw.elapsed().nanoseconds()) / 1e3) / f64(iters)
}

fn main() {
	repo_root := os.dir(os.dir(os.real_path(@FILE)))
	vmod_dir := os.dir(repo_root)
	bench_src := os.join_path(repo_root, 'benchmarks', 'science_mcp_bench.v')
	vmod_env := os.getenv_opt('VMODULES') or { vmod_dir }

	tmp_dir := os.join_path(os.temp_dir(), 'science_mcp_bench_${os.getpid()}')
	os.mkdir_all(tmp_dir) or {
		eprintln('error: failed to create temp dir ${tmp_dir}: ${err}')
		exit(1)
	}
	defer {
		os.rmdir_all(tmp_dir) or {}
	}

	bin_path := os.join_path(tmp_dir, 'science_mcp_bench')
	v_args := ['-no-parallel', '-cc', 'gcc', '-prod', '-cflags', '-fno-lto', '-o', bin_path, bench_src]

	is_ci := os.getenv('CI') == 'true'
	flock_exe := os.find_abs_path_of_executable('flock') or { '' }
	systemd_exe := os.find_abs_path_of_executable('systemd-run') or { '' }
	v_exe := os.find_abs_path_of_executable('v') or {
		eprintln('error: v executable not found in PATH')
		exit(1)
	}

	mut build_code := 0
	if !is_ci && flock_exe.len > 0 && systemd_exe.len > 0 {
		mut cmd_args := [
			'/tmp/vlang_science_v.lock',
			systemd_exe,
			'--user',
			'--scope',
			'--quiet',
			'-p',
			'MemoryMax=2G',
			'-p',
			'MemorySwapMax=0',
			'-p',
			'CPUQuota=150%',
			'/usr/bin/env',
			'VJOBS=1',
			'VMODULES=${vmod_env}',
			v_exe,
		]
		cmd_args << v_args
		build_code, _ = run_process(flock_exe, cmd_args, vmod_dir, map[string]string{}, false) or {
			eprintln('error: build failed: ${err}')
			exit(1)
		}
	} else {
		build_code, _ = run_process(v_exe, v_args, vmod_dir, {
			'VJOBS':    '1'
			'VMODULES': vmod_env
		}, false) or {
			eprintln('error: build failed: ${err}')
			exit(1)
		}
	}
	if build_code != 0 {
		exit(build_code)
	}

	taskset_exe := os.find_abs_path_of_executable('taskset') or { '' }
	mut run_exe := bin_path
	mut run_args := os.args[1..].clone()
	if taskset_exe.len > 0 {
		run_exe = taskset_exe
		mut pinned := ['-c', '0', bin_path]
		pinned << os.args[1..]
		run_args = pinned.clone()
	}
	run_code, out := run_process(run_exe, run_args, '', map[string]string{}, true) or {
		eprintln('error: benchmark execution failed: ${err}')
		exit(1)
	}
	if out.trim_space().len > 0 {
		println(out.trim_space())
	}
	if run_code != 0 {
		exit(run_code)
	}

	iters := if '--smoke' in os.args[1..] { 25 } else { 500 }
	us := run_v_json2_baseline(iters)
	println('v_json2_tools_list_us=${us:.3f}')
}
