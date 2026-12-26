module tools

import encoding.binary
import json2 as json
import os

struct GgufReader {
	data []u8
mut:
	pos int
}

fn (mut r GgufReader) read_u32() !u32 {
	if r.pos + 4 > r.data.len {
		return error('gguf: unexpected EOF reading u32')
	}
	v := binary.little_endian_u32(r.data[r.pos..r.pos + 4])
	r.pos += 4
	return v
}

fn (mut r GgufReader) read_u64() !u64 {
	if r.pos + 8 > r.data.len {
		return error('gguf: unexpected EOF reading u64')
	}
	v := binary.little_endian_u64(r.data[r.pos..r.pos + 8])
	r.pos += 8
	return v
}

fn (mut r GgufReader) read_string() !string {
	n := r.read_u64()!
	if n > 65536 || r.pos + int(n) > r.data.len {
		return error('gguf: invalid or oversized string length (${n})')
	}
	s := r.data[r.pos..r.pos + int(n)].bytestr()
	r.pos += int(n)
	return s
}

fn (mut r GgufReader) skip_value(vtype u32) !string {
	match vtype {
		0 { // UINT8
			if r.pos + 1 > r.data.len {
				return error('gguf: EOF u8')
			}
			v := r.data[r.pos]
			r.pos++
			return v.str()
		}
		1 { // INT8
			if r.pos + 1 > r.data.len {
				return error('gguf: EOF i8')
			}
			v := i8(r.data[r.pos])
			r.pos++
			return v.str()
		}
		2 { // UINT16
			if r.pos + 2 > r.data.len {
				return error('gguf: EOF u16')
			}
			v := binary.little_endian_u16(r.data[r.pos..r.pos + 2])
			r.pos += 2
			return v.str()
		}
		3 { // INT16
			if r.pos + 2 > r.data.len {
				return error('gguf: EOF i16')
			}
			v := i16(binary.little_endian_u16(r.data[r.pos..r.pos + 2]))
			r.pos += 2
			return v.str()
		}
		4 { // UINT32
			return r.read_u32()!.str()
		}
		5 { // INT32
			return i32(r.read_u32()!).str()
		}
		6 { // FLOAT32
			u := r.read_u32()!
			return 'f32_bits(${u})'
		}
		7 { // BOOL
			if r.pos + 1 > r.data.len {
				return error('gguf: EOF bool')
			}
			v := r.data[r.pos] != 0
			r.pos++
			return v.str()
		}
		8 { // STRING
			return r.read_string()!
		}
		9 { // ARRAY
			elem_type := r.read_u32()!
			count := r.read_u64()!
			if count > 4096 {
				return error('gguf: array metadata length (${count}) exceeds safe inspection cap (4096)')
			}
			for _ in 0 .. int(count) {
				_ = r.skip_value(elem_type)!
			}
			return '[array len=${count}]'
		}
		10 { // UINT64
			return r.read_u64()!.str()
		}
		11 { // INT64
			return i64(r.read_u64()!).str()
		}
		12 { // FLOAT64
			u := r.read_u64()!
			return 'f64_bits(${u})'
		}
		else {
			return error('gguf: unsupported metadata value type ${vtype}')
		}
	}
}

fn ggml_type_name(t u32) string {
	return match t {
		0 { 'F32' }
		1 { 'F16' }
		2 { 'Q4_0' }
		3 { 'Q4_1' }
		6 { 'Q5_0' }
		7 { 'Q5_1' }
		8 { 'Q8_0' }
		9 { 'Q8_1' }
		10 { 'Q2_K' }
		11 { 'Q3_K' }
		12 { 'Q4_K' }
		13 { 'Q5_K' }
		14 { 'Q6_K' }
		15 { 'Q8_K' }
		30 { 'BF16' }
		else { 'TYPE_${t}' }
	}
}

// run_llama_inspect_gguf safely parses a GGUF v2/v3 file header, metadata KV pairs, and tensor quantization table inside `workspace_root`.
pub fn run_llama_inspect_gguf(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['path', 'max_tensors'])!

	path_val := obj['path'] or { return error('llama_inspect_gguf: missing required field `path`') }
	rel_path := strict_string(path_val, 'path')!
	safe_path := validate_workspace_path(policy.workspace_root, rel_path)!
	max_tensors := if v := obj['max_tensors'] { strict_int(v, 'max_tensors')! } else { 64 }
	if max_tensors < 1 || max_tensors > 256 {
		return error('llama_inspect_gguf: max_tensors (${max_tensors}) must be in 1..256')
	}

	file_size := os.file_size(safe_path)
	read_cap := if file_size < u64(policy.max_gguf_header_bytes) {
		int(file_size)
	} else {
		policy.max_gguf_header_bytes
	}
	if read_cap < 24 {
		return error('llama_inspect_gguf: file `${rel_path}` is too small to contain a valid GGUF header')
	}

	mut f := os.open(safe_path)!
	defer {
		f.close()
	}
	mut buf := []u8{len: read_cap}
	n_read := f.read(mut buf)!
	if n_read < 24 {
		return error('llama_inspect_gguf: truncated GGUF header read')
	}

	mut r := GgufReader{
		data: buf[..n_read].clone()
	}
	magic := r.read_u32()!
	if magic != u32(0x46554747) {
		return error('llama_inspect_gguf: invalid GGUF magic (expected 0x46554747 `GGUF`)')
	}
	version := r.read_u32()!
	if version < 2 || version > 3 {
		return error('llama_inspect_gguf: unsupported GGUF version ${version} (expected 2 or 3)')
	}
	tensor_count := r.read_u64()!
	kv_count := r.read_u64()!
	if kv_count > 1024 {
		return error('llama_inspect_gguf: metadata_kv_count (${kv_count}) exceeds safe inspection cap (1024)')
	}

	mut metadata := map[string]json.Any{}
	mut architecture := 'unknown'
	for _ in 0 .. int(kv_count) {
		key := r.read_string()!
		vtype := r.read_u32()!
		val_str := r.skip_value(vtype)!
		if key == 'general.architecture' {
			architecture = val_str
		}
		if metadata.len < 64 {
			metadata[key] = json.Any(val_str)
		}
	}

	inspect_n := if tensor_count < u64(max_tensors) { int(tensor_count) } else { max_tensors }
	mut tensors := []json.Any{cap: inspect_n}
	mut quant_counts := map[string]int{}
	mut total_params := u64(0)
	for _ in 0 .. inspect_n {
		if r.pos >= r.data.len {
			break
		}
		t_name := r.read_string()!
		n_dims := r.read_u32()!
		if n_dims > 8 {
			return error('llama_inspect_gguf: tensor `${t_name}` has unsupported rank ${n_dims}')
		}
		mut dims := []json.Any{cap: int(n_dims)}
		mut elems := u64(1)
		for _ in 0 .. int(n_dims) {
			d := r.read_u64()!
			dims << json.Any(i64(d))
			elems *= d
		}
		gtype := r.read_u32()!
		offset := r.read_u64()!
		qname := ggml_type_name(gtype)
		quant_counts[qname] = quant_counts[qname] + 1
		total_params += elems
		tensors << json.Any({
			'name':     json.Any(t_name)
			'dims':     json.Any(dims)
			'elements': json.Any(i64(elems))
			'quant':    json.Any(qname)
			'offset':   json.Any(i64(offset))
		})
	}

	mut q_map := map[string]json.Any{}
	for k, v in quant_counts {
		q_map[k] = json.Any(v)
	}

	return json.encode({
		'path':             json.Any(rel_path)
		'file_size_bytes':  json.Any(i64(file_size))
		'gguf_version':     json.Any(int(version))
		'architecture':     json.Any(architecture)
		'tensor_count':     json.Any(i64(tensor_count))
		'kv_count':         json.Any(i64(kv_count))
		'inspected_params': json.Any(i64(total_params))
		'quant_breakdown':  json.Any(q_map)
		'metadata_preview': json.Any(metadata)
		'tensors_preview':  json.Any(tensors)
	})
}

// run_llama_memory_budget estimates weights, GQA KV-cache, and activation memory budgets across GGUF quantization tiers.
pub fn run_llama_memory_budget(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['params_billions', 'quant', 'n_layers', 'n_kv_heads', 'head_dim',
		'context_length', 'batch_size', 'kv_dtype'])!

	params_b := if v := obj['params_billions'] { strict_f64(v, 'params_billions')! } else { 8.0 }
	if params_b <= 0.0 || params_b > 2000.0 {
		return error('llama_memory_budget: params_billions (${params_b}) must be in (0, 2000]')
	}
	quant := if v := obj['quant'] { strict_string(v, 'quant')!.to_lower() } else { 'q4_k_m' }
	bits_per_weight := match quant {
		'f32' { 32.0 }
		'f16', 'bf16' { 16.0 }
		'q8_0' { 8.5 }
		'q6_k' { 6.56 }
		'q5_k' { 5.5 }
		'q4_k_m' { 4.85 }
		'q4_0' { 4.5 }
		'q3_k' { 3.44 }
		'q2_k' { 2.63 }
		else { return error('llama_memory_budget: unsupported quant `${quant}`') }
	}
	n_layers := if v := obj['n_layers'] { strict_int(v, 'n_layers')! } else { 32 }
	n_kv_heads := if v := obj['n_kv_heads'] { strict_int(v, 'n_kv_heads')! } else { 8 }
	head_dim := if v := obj['head_dim'] { strict_int(v, 'head_dim')! } else { 128 }
	ctx_len := if v := obj['context_length'] { strict_int(v, 'context_length')! } else { 8192 }
	batch := if v := obj['batch_size'] { strict_int(v, 'batch_size')! } else { 1 }
	if n_layers < 1 || n_kv_heads < 1 || head_dim < 1 || ctx_len < 1 || batch < 1 {
		return error('llama_memory_budget: architectural dimensions and context_length must be positive')
	}
	kv_dtype := if v := obj['kv_dtype'] { strict_string(v, 'kv_dtype')!.to_lower() } else { 'f16' }
	kv_bytes := match kv_dtype {
		'f32' { 4.0 }
		'f16', 'bf16' { 2.0 }
		'q8_0' { 1.0 }
		'q4_0' { 0.5 }
		else { return error('llama_memory_budget: unsupported kv_dtype `${kv_dtype}`') }
	}

	gib := 1024.0 * 1024.0 * 1024.0
	weights_bytes := params_b * 1e9 * (bits_per_weight / 8.0)
	// 2 tensors (K and V) per layer * kv_heads * head_dim * ctx_len * batch * kv_bytes
	kv_cache_bytes := 2.0 * f64(n_layers) * f64(n_kv_heads) * f64(head_dim) * f64(ctx_len) * f64(batch) * kv_bytes
	activation_bytes := 0.15 * weights_bytes + 256.0 * 1024.0 * 1024.0
	total_bytes := weights_bytes + kv_cache_bytes + activation_bytes

	return json.encode({
		'params_billions': json.Any(params_b)
		'quant':           json.Any(quant)
		'bits_per_weight': json.Any(bits_per_weight)
		'kv_dtype':        json.Any(kv_dtype)
		'context_length':  json.Any(ctx_len)
		'weights_gib':     json.Any(weights_bytes / gib)
		'kv_cache_gib':    json.Any(kv_cache_bytes / gib)
		'activation_gib':  json.Any(activation_bytes / gib)
		'total_gib':       json.Any(total_bytes / gib)
		'fits_8gib_vram':  json.Any(total_bytes / gib <= 8.0)
		'fits_16gib_vram': json.Any(total_bytes / gib <= 16.0)
		'fits_24gib_vram': json.Any(total_bytes / gib <= 24.0)
	})
}
