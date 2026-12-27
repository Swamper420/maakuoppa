extends RefCounted
## The light of the night: weather and hour in, plain numbers out. The Mobile renderer stores light in 10 bits up to 2.0:
## a night lit as dark as it is would break into coloured bands. So snow in moonlight is about 0.3, in cloud 0.15, a
## searchlight reaches 2, and the tone mapping makes it night. All colours are linear.

const CALM := {temperature = -14.0, snowfall = 0.0, wind = 0.1, fog = 0.1, cloud = 1.0, moon = 0.8}
const GAIN := 4.5
const MOON_AZ := -38.0             # degrees from north; stands still, a night is only fourteen minutes
const MOON_EL := 34.0


static func moon_dir() -> Vector3:
	var a := deg_to_rad(MOON_AZ)
	var e := deg_to_rad(MOON_EL)
	return Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))


static func _v(r: float, g: float, b: float) -> Vector3:
	return Vector3(r, g, b)


static func build(w: Dictionary, hour: float) -> Dictionary:
	var cloud: float = w.cloud
	var moon: float = w.moon
	var snow: float = w.snowfall
	var fog: float = w.fog
	var clear := 1.0 - smoothstep(0.0, 0.85, cloud)
	var dawn := smoothstep(28.9, 30.3, hour)
	var veil := lerpf(1.0, 0.30, pow(cloud, 0.8)) * (1.0 - 0.45 * snow) * (1.0 - 0.4 * fog)      # moonlight left as a direction
	var glow := moon * (0.35 + 0.65 * cloud)                                                    # and what the cloud spreads
	var zen := _v(0.0060, 0.0085, 0.0138) * GAIN * (0.55 + 0.75 * moon)
	var cl := _v(0.0270, 0.0315, 0.0385) * GAIN * (0.42 + 0.75 * glow) * (1.0 - 0.18 * snow)
	var hor := (_v(0.0125, 0.0165, 0.0245) * GAIN * (0.5 + 0.7 * moon)).lerp(cl * 0.92, smoothstep(0.1, 0.9, cloud))
	hor = hor.lerp(cl * 1.05, 0.5 * snow)
	var dw := _v(0.060, 0.082, 0.112) * GAIN * dawn * lerpf(1.0, 0.62, cloud)
	hor += dw * 0.8
	var sun := 0.135 * GAIN * moon * veil * (1.0 - dawn * 0.5)
	var ground := (hor * 0.5 + zen * 0.2 + cl * cloud * 0.45 + _v(0.72, 0.84, 1.0) * sun * 0.15) * 0.75 + dw * 0.35
	# the same light as the sky gives, for the snow: worked out here because filtered sky maps have too few bits for a night
	var lid := smoothstep(0.1, 0.7, cloud)
	var up := (zen * 0.62 + hor * 0.38).lerp(cl * 1.10, lid) + dw * 0.55
	return {
		amb_up = up, amb_low = ground.lerp(hor, 0.35), amb_moon = _v(0.030, 0.034, 0.039) * GAIN * moon * (0.25 + 0.75 * cloud) * (1.0 - 0.5 * snow),
		zenith = zen, cloud_color = cl, horizon = hor, ground = ground, dawn = dw, moon = moon * (1.0 - 0.7 * snow) * (1.0 - 0.5 * fog) * (1.0 - dawn * 0.6),
		moon_e = sun, moon_color = Color(0.78, 0.885, 1.0), clear = clear, haze = clampf(0.05 + 0.55 * fog + 0.45 * snow, 0.0, 0.95),
		fog = 0.0022 + 0.030 * fog * fog + 0.008 * fog + 0.026 * snow * snow + 0.006 * snow + 0.0035 * w.wind * snow,
		stars = clear * (1.0 - fog * 0.8) * (1.0 - dawn) * (1.15 - 0.45 * moon) * 1.6, aurora = 0.026 * GAIN * clear * smoothstep(-25.0, -31.0, w.temperature) * (1.0 - dawn),
		seen = lerpf(lerpf(0.62, 0.46, smoothstep(0.0, 0.8, cloud)), 0.85, dawn), exposure = 0.72 * lerpf(1.0, 0.72, dawn), blur = lerpf(0.55, 2.6, cloud), penumbra = lerpf(0.035, 0.42, smoothstep(0.1, 0.9, cloud)),
		sparkle = clampf(1.0 - cloud * 0.55 - snow * 0.4, 0.0, 1.0), flake = (hor * 2.1 + _v(0.7, 0.83, 1.0) * sun * 0.6),
	}
