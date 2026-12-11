module tools

import json2 as json
import math
import os

// forbidden_exec_tool_names lists arbitrary execution tool names that MUST NEVER be registered by default.
pub const forbidden_exec_tool_names = [
	'run_shell',
	'eval_v_code',
	'exec_shell',
	'execute_command',
	'os_execute',
	'run_command',
	'shell',
	'bash',
	'sh',
	'eval',
]

// ToolPolicy configures strict resource, dimension, and workspace boundaries for Science MCP tools.
@[params]
pub struct ToolPolicy {
pub:
	workspace_root         string
	vmodules_roots         []string
	max_matrix_dim         int = 256
	max_ode_steps          int = 5000
	max_statevector_qubits int = 14
	max_stabilizer_qubits  int = 100
	max_circuit_gates      int = 2000
	max_shots              int = 4096
	max_pinn_epochs        int = 500
	max_pinn_collocation   int = 64
	max_pinn_hidden_dim    int = 32
	max_sim_steps          int = 2000
	max_csv_bytes          int = 1_048_576
	max_query_rows         int = 10_000
}

// default_tool_policy constructs a bounded `ToolPolicy` anchored to `workspace_root`.
pub fn default_tool_policy(workspace_root string) ToolPolicy {
	return ToolPolicy{
		workspace_root: workspace_root
	}
}

// is_forbidden_exec_tool reports whether `name` matches a prohibited arbitrary-execution tool identifier.
pub fn is_forbidden_exec_tool(name string) bool {
	normalized := name.trim_space().to_lower()
	return normalized in forbidden_exec_tool_names
}

// validate_workspace_path resolves `rel_path` strictly inside `workspace_root`, rejecting traversal and symlink escapes.
pub fn validate_workspace_path(workspace_root string, rel_path string) !string {
	if workspace_root.trim_space() == '' {
		return error('tools.validate_workspace_path: workspace_root is not configured')
	}
	if !os.is_dir(workspace_root) {
		return error('tools.validate_workspace_path: workspace_root `${workspace_root}` does not exist')
	}
	trimmed := rel_path.trim_space()
	if trimmed == '' {
		return error('tools.validate_workspace_path: empty path')
	}
	if trimmed.contains('\x00') {
		return error('tools.validate_workspace_path: NUL byte rejected')
	}
	lower := trimmed.to_lower()
	if lower.contains('%2e') || lower.contains('%2f') || lower.contains('%5c') {
		return error('tools.validate_workspace_path: encoded path traversal sequence rejected')
	}
	if trimmed.contains('\\') {
		return error('tools.validate_workspace_path: backslash path separator rejected')
	}
	if trimmed.starts_with('/') || trimmed.starts_with('~') {
		return error('tools.validate_workspace_path: absolute or home-relative paths are rejected; pass a path relative to workspace_root')
	}
	for seg in trimmed.split('/') {
		if seg == '..' {
			return error('tools.validate_workspace_path: parent-directory traversal `..` is forbidden')
		}
	}
	canon_root := os.real_path(workspace_root).trim_right('/')
	if canon_root == '' {
		return error('tools.validate_workspace_path: filesystem root `/` is not an allowed workspace_root')
	}
	joined := os.join_path(canon_root, trimmed)
	if !os.exists(joined) {
		return error('tools.validate_workspace_path: file `${trimmed}` not found inside workspace_root')
	}
	if !os.is_file(joined) {
		return error('tools.validate_workspace_path: `${trimmed}` is not a regular file')
	}
	canon_target := os.real_path(joined)
	if canon_target != canon_root && !canon_target.starts_with(canon_root + '/') {
		return error('tools.validate_workspace_path: resolved symlink escapes workspace_root')
	}
	return canon_target
}

fn decode_json_object(raw string) !map[string]json.Any {
	trimmed := raw.trim_space()
	payload := if trimmed == '' { '{}' } else { trimmed }
	val := json.decode[json.Any](payload) or {
		return error('tools: invalid JSON arguments: ${err.msg()}')
	}
	match val {
		map[string]json.Any {
			return val
		}
		else {
			return error('tools: arguments must be a JSON object')
		}
	}
}

fn reject_unknown_keys(obj map[string]json.Any, allowed []string) ! {
	for k, _ in obj {
		if k !in allowed {
			return error('tools: unexpected argument `${k}`')
		}
	}
}

fn strict_f64(val json.Any, field string) !f64 {
	res := match val {
		f64 {
			val
		}
		f32 {
			f64(val)
		}
		int {
			f64(val)
		}
		i64 {
			f64(val)
		}
		i32 {
			f64(val)
		}
		i16 {
			f64(val)
		}
		i8 {
			f64(val)
		}
		u64 {
			f64(val)
		}
		u32 {
			f64(val)
		}
		u16 {
			f64(val)
		}
		u8 {
			f64(val)
		}
		else {
			return error('tools: field `${field}` must be a finite number')
		}
	}
	if !math.is_finite(res) {
		return error('tools: field `${field}` must be finite')
	}
	return res
}

fn strict_int(val json.Any, field string) !int {
	match val {
		int {
			return val
		}
		i64 {
			if val < i64(min_i32) || val > i64(max_i32) {
				return error('tools: integer field `${field}` out of 32-bit range')
			}
			return int(val)
		}
		i32 {
			return int(val)
		}
		i16 {
			return int(val)
		}
		i8 {
			return int(val)
		}
		u32 {
			if val > u32(max_i32) {
				return error('tools: integer field `${field}` out of 32-bit range')
			}
			return int(val)
		}
		u16 {
			return int(val)
		}
		u8 {
			return int(val)
		}
		f64 {
			if !math.is_finite(val) || math.floor(val) != val || val < f64(min_i32)
				|| val > f64(max_i32) {
				return error('tools: field `${field}` must be an integer')
			}
			return int(val)
		}
		else {
			return error('tools: field `${field}` must be an integer')
		}
	}
}

fn strict_string(val json.Any, field string) !string {
	match val {
		string {
			return val
		}
		else {
			return error('tools: field `${field}` must be a string')
		}
	}
}

fn strict_array(val json.Any, field string) ![]json.Any {
	match val {
		[]json.Any {
			return val
		}
		else {
			return error('tools: field `${field}` must be an array')
		}
	}
}

fn strict_object(val json.Any, field string) !map[string]json.Any {
	match val {
		map[string]json.Any {
			return val
		}
		else {
			return error('tools: field `${field}` must be an object')
		}
	}
}
