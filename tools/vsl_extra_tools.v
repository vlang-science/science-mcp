module tools

import json2 as json
import math
import vsl.fft
import vsl.fit
import vsl.func
import vsl.integrate
import vsl.ml
import vsl.roots
import vsl.stats

// run_vsl_fft_spectrum computes a bounded 1D complex FFT spectrum via `vsl.fft` with Parseval energy check.
pub fn run_vsl_fft_spectrum(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['signal', 'sample_rate', 'top_k'])!
	sig_val := obj['signal'] or { return error('vsl_fft_spectrum: missing required field `signal`') }
	signal := strict_f64_array(sig_val, 'signal', 2, policy.max_fft_len)!
	n := signal.len

	sample_rate := if v := obj['sample_rate'] { strict_f64(v, 'sample_rate')! } else { 1.0 }
	if sample_rate <= 0.0 {
		return error('vsl_fft_spectrum: sample_rate must be positive')
	}
	top_k := if v := obj['top_k'] { strict_int(v, 'top_k')! } else { 8 }
	if top_k < 1 || top_k > 64 {
		return error('vsl_fft_spectrum: top_k (${top_k}) must be in 1..64')
	}

	mut time_energy := 0.0
	mut interleaved := []f64{len: n * 2}
	for i in 0 .. n {
		interleaved[2 * i] = signal[i]
		interleaved[2 * i + 1] = 0.0
		time_energy += signal[i] * signal[i]
	}

	plan := fft.create_complex_plan_f64(n)!
	defer {
		fft.destroy_plan(plan)
	}
	status := fft.forward_complex_f64(plan, mut interleaved)
	if status != 0 {
		return error('vsl_fft_spectrum: FFT forward transform returned status ${status}')
	}

	mut magnitudes := []f64{len: n}
	mut freq_energy := 0.0
	mut dominant_bin := 0
	mut dominant_mag := -1.0
	half := n / 2 + 1
	for k in 0 .. n {
		re := interleaved[2 * k]
		im := interleaved[2 * k + 1]
		mag := math.sqrt(re * re + im * im)
		magnitudes[k] = mag
		freq_energy += (re * re + im * im) / f64(n)
		if k < half && mag > dominant_mag {
			dominant_mag = mag
			dominant_bin = k
		}
	}

	limit := if half < top_k { half } else { top_k }
	mut bins := []json.Any{cap: limit}
	for k in 0 .. limit {
		re := interleaved[2 * k]
		im := interleaved[2 * k + 1]
		bins << json.Any({
			'bin':       json.Any(k)
			'freq_hz':   json.Any(f64(k) * sample_rate / f64(n))
			'magnitude': json.Any(magnitudes[k])
			'phase_rad': json.Any(math.atan2(im, re))
		})
	}

	preview_len := if n < 64 { n } else { 64 }
	return json.encode({
		'length':              json.Any(n)
		'sample_rate':         json.Any(sample_rate)
		'dominant_bin':        json.Any(dominant_bin)
		'dominant_freq_hz':    json.Any(f64(dominant_bin) * sample_rate / f64(n))
		'dominant_magnitude':  json.Any(dominant_mag)
		'time_energy':         json.Any(time_energy)
		'parseval_energy':     json.Any(freq_energy)
		'parseval_abs_error':  json.Any(math.abs(time_energy - freq_energy))
		'magnitudes':          json.Any(magnitudes[..preview_len].map(json.Any(it)))
		'spectrum_bins_first': json.Any(bins)
	})
}

// run_vsl_stats_inference computes descriptive stats, confidence intervals, t-test, correlation, and linear fit via `vsl.stats` and `vsl.fit`.
pub fn run_vsl_stats_inference(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['x', 'y', 'mu0', 'confidence', 'ddof'])!
	x_val := obj['x'] or { return error('vsl_stats_inference: missing required field `x`') }
	x := strict_f64_array(x_val, 'x', 2, policy.max_stats_len)!
	ddof := if v := obj['ddof'] { strict_int(v, 'ddof')! } else { 1 }
	if ddof < 0 || ddof >= x.len {
		return error('vsl_stats_inference: ddof (${ddof}) must be in 0..${x.len - 1}')
	}
	confidence := if v := obj['confidence'] { strict_f64(v, 'confidence')! } else { 0.95 }
	if confidence <= 0.0 || confidence >= 1.0 {
		return error('vsl_stats_inference: confidence (${confidence}) must be in (0, 1)')
	}

	summary := stats.summarize_with_policy(x, ddof, .reject)!
	mad := stats.median_absolute_deviation(x)!
	ci := stats.mean_confidence_interval(x, confidence)!

	mut out := {
		'count':      json.Any(summary.count)
		'mean':       json.Any(summary.mean)
		'variance':   json.Any(summary.variance)
		'stddev':     json.Any(summary.stddev)
		'min':        json.Any(summary.min)
		'max':        json.Any(summary.max)
		'mad':        json.Any(mad)
		'ci_lower':   json.Any(ci.lower)
		'ci_upper':   json.Any(ci.upper)
		'confidence': json.Any(ci.confidence)
	}

	if mu_val := obj['mu0'] {
		mu0 := strict_f64(mu_val, 'mu0')!
		tt := stats.t_test_one_sample(x, mu0, .two_sided)!
		out['t_test'] = json.Any({
			'mu0':            json.Any(mu0)
			'statistic':      json.Any(tt.statistic)
			'p_value':        json.Any(tt.p_value)
			'df':             json.Any(tt.df)
			'standard_error': json.Any(tt.standard_error)
		})
	}

	if y_val := obj['y'] {
		y := strict_f64_array(y_val, 'y', 2, policy.max_stats_len)!
		if y.len != x.len {
			return error('vsl_stats_inference: `y` length (${y.len}) must equal `x` length (${x.len})')
		}
		corr := stats.pearson_correlation(x, y)!
		cov := stats.sample_covariance(x, y)!
		intercept, slope, _, _, chi2 := fit.linear_sigma(x, y)
		out['bivariate'] = json.Any({
			'pearson_r':        json.Any(corr)
			'covariance':       json.Any(cov)
			'linear_intercept': json.Any(intercept)
			'linear_slope':     json.Any(slope)
			'linear_chi2':      json.Any(chi2)
		})
	}

	return json.encode(out)
}

fn eval_builtin_scalar(family string, x f64, coeffs []f64) f64 {
	match family {
		'trig_shifted' {
			amp := if coeffs.len >= 1 { coeffs[0] } else { 1.0 }
			shift := if coeffs.len >= 2 { coeffs[1] } else { 0.0 }
			return amp * math.sin(x) - shift
		}
		'exp_decay' {
			scale := if coeffs.len >= 1 { coeffs[0] } else { 1.0 }
			shift := if coeffs.len >= 2 { coeffs[1] } else { 0.5 }
			return math.exp(-scale * x) - shift
		}
		else {
			// polynomial: c0 + c1*x + c2*x^2 + ...
			mut acc := 0.0
			mut p := 1.0
			for c in coeffs {
				acc += c * p
				p *= x
			}
			return acc
		}
	}
}

// run_vsl_roots_integrate performs bounded root finding (`vsl.roots`) and quadrature (`vsl.integrate`) on built-in analytic families.
pub fn run_vsl_roots_integrate(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['operation', 'family', 'coeffs', 'a', 'b', 'tol', 'max_iter',
		'n_subintervals'])!

	op := if v := obj['operation'] {
		strict_string(v, 'operation')!.to_lower()
	} else {
		'root_bisection'
	}
	if op !in ['root_bisection', 'root_secant', 'integrate_simpson', 'integrate_trapezoidal'] {
		return error('vsl_roots_integrate: unsupported operation `${op}`')
	}
	family := if v := obj['family'] { strict_string(v, 'family')!.to_lower() } else { 'polynomial' }
	if family !in ['polynomial', 'trig_shifted', 'exp_decay'] {
		return error('vsl_roots_integrate: unsupported family `${family}`')
	}
	coeffs := if v := obj['coeffs'] {
		strict_f64_array(v, 'coeffs', 1, 16)!
	} else {
		[-2.0, 0.0, 1.0]
	}
	a := if v := obj['a'] { strict_f64(v, 'a')! } else { 0.0 }
	b := if v := obj['b'] { strict_f64(v, 'b')! } else { 2.0 }
	if b <= a || b - a > 1000.0 {
		return error('vsl_roots_integrate: interval (b - a) must be in (0, 1000]')
	}
	tol := if v := obj['tol'] { strict_f64(v, 'tol')! } else { 1e-8 }
	if tol <= 0.0 || tol > 1.0 {
		return error('vsl_roots_integrate: tol must be in (0, 1]')
	}
	max_iter := if v := obj['max_iter'] { strict_int(v, 'max_iter')! } else { 200 }
	if max_iter < 1 || max_iter > 2000 {
		return error('vsl_roots_integrate: max_iter (${max_iter}) must be in 1..2000')
	}

	f := func.Fn.new(
		f: fn [family, coeffs] (x f64, _ []f64) f64 {
			return eval_builtin_scalar(family, x, coeffs)
		}
	)

	match op {
		'root_bisection' {
			mut solver := roots.Bisection.new(f,
				xmin:   a
				xmax:   b
				epsabs: tol
				epsrel: tol
				n_max:  max_iter
			)
			iter := solver.solve() or {
				return error('vsl_roots_integrate: bisection did not bracket a root on [${a}, ${b}]')
			}
			return json.encode({
				'operation':  json.Any(op)
				'family':     json.Any(family)
				'root':       json.Any(iter.x)
				'residual':   json.Any(eval_builtin_scalar(family, iter.x, coeffs))
				'iterations': json.Any(solver.n_iter)
			})
		}
		'root_secant' {
			root := roots.secant(f, a, b, tol, max_iter)!
			return json.encode({
				'operation': json.Any(op)
				'family':    json.Any(family)
				'root':      json.Any(root)
				'residual':  json.Any(eval_builtin_scalar(family, root, coeffs))
			})
		}
		'integrate_trapezoidal' {
			n_sub := if v := obj['n_subintervals'] { strict_int(v, 'n_subintervals')! } else { 200 }
			if n_sub < 2 || n_sub > 4000 {
				return error('vsl_roots_integrate: n_subintervals (${n_sub}) must be in 2..4000')
			}
			val := integrate.trapezoidal(f, a, b, n_sub)!
			return json.encode({
				'operation':      json.Any(op)
				'family':         json.Any(family)
				'integral':       json.Any(val)
				'n_subintervals': json.Any(n_sub)
			})
		}
		else {
			mut n_sub := if v := obj['n_subintervals'] {
				strict_int(v, 'n_subintervals')!
			} else {
				200
			}
			if n_sub < 2 || n_sub > 4000 {
				return error('vsl_roots_integrate: n_subintervals (${n_sub}) must be in 2..4000')
			}
			if n_sub % 2 != 0 {
				n_sub++
			}
			val := integrate.simpson(f, a, b, n_sub)!
			return json.encode({
				'operation':      json.Any(op)
				'family':         json.Any(family)
				'integral':       json.Any(val)
				'n_subintervals': json.Any(n_sub)
			})
		}
	}
}

// run_vsl_ml_analyze runs bounded classical ML (`pca` or `kmeans`) via `vsl.ml`.
pub fn run_vsl_ml_analyze(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['algorithm', 'data', 'n_components', 'k', 'epochs', 'seed'])!

	alg := if v := obj['algorithm'] { strict_string(v, 'algorithm')!.to_lower() } else { 'pca' }
	if alg !in ['pca', 'kmeans'] {
		return error('vsl_ml_analyze: unsupported algorithm `${alg}` (expected pca or kmeans)')
	}
	data_val := obj['data'] or { return error('vsl_ml_analyze: missing required field `data`') }
	max_rows := if policy.max_matrix_dim < 256 { policy.max_matrix_dim } else { 256 }
	data := strict_matrix_f64(data_val, 'data', max_rows, 32)!
	if data.len < 2 {
		return error('vsl_ml_analyze: `data` requires at least 2 samples')
	}

	if alg == 'pca' {
		n_features := data[0].len
		n_comp := if v := obj['n_components'] {
			strict_int(v, 'n_components')!
		} else {
			if n_features >= 2 { 2 } else { 1 }
		}
		if n_comp < 1 || n_comp > n_features {
			return error('vsl_ml_analyze: n_components (${n_comp}) must be in 1..${n_features}')
		}
		mut model := ml.new_pca(n_comp)!
		projected := model.fit_transform(data)!
		mut proj_json := []json.Any{cap: projected.len}
		for row in projected {
			proj_json << json.Any(row.map(json.Any(it)))
		}
		return json.encode({
			'algorithm':                json.Any('pca')
			'n_samples':                json.Any(model.n_samples)
			'n_features':               json.Any(model.n_features)
			'n_components':             json.Any(n_comp)
			'explained_variance':       json.Any(model.explained_variance.map(json.Any(it)))
			'explained_variance_ratio': json.Any(model.explained_variance_ratio.map(json.Any(it)))
			'projected':                json.Any(proj_json)
		})
	}

	k := if v := obj['k'] { strict_int(v, 'k')! } else { 2 }
	if k < 1 || k > data.len || k > 16 {
		return error('vsl_ml_analyze: k (${k}) must be in 1..min(n_samples, 16)')
	}
	epochs := if v := obj['epochs'] { strict_int(v, 'epochs')! } else { 100 }
	if epochs < 1 || epochs > 500 {
		return error('vsl_ml_analyze: epochs (${epochs}) must be in 1..500')
	}
	seed := if v := obj['seed'] { u64(strict_int(v, 'seed')!) } else { u64(42) }

	mut km := ml.Kmeans.from_matrix(data, k)!
	labels := km.fit_predict(ml.KmeansFitConfig{
		seed:   if seed == 0 { u64(1) } else { seed }
		epochs: epochs
	})!
	mut centroids_json := []json.Any{cap: km.centroids.len}
	for c in km.centroids {
		centroids_json << json.Any(c.map(json.Any(it)))
	}
	return json.encode({
		'algorithm':  json.Any('kmeans')
		'k':          json.Any(k)
		'inertia':    json.Any(km.inertia())
		'labels':     json.Any(labels.map(json.Any(it)))
		'nb_members': json.Any(km.nb_members.map(json.Any(it)))
		'centroids':  json.Any(centroids_json)
	})
}
