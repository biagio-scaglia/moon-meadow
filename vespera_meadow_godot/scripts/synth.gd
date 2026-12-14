extends RefCounted
# Suoni sintetizzati al volo (niente file audio): fruscii, colpi, rintocchi.

const MIX: float = 22050.0


# ---------------------------------------------------------------- suoni sintetizzati
static func voice(parent: Node, volume: float) -> AudioStreamGeneratorPlayback:
	var player := AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX
	gen.buffer_length = 0.5
	player.stream = gen
	player.volume_db = volume
	parent.add_child(player)
	player.play()
	return player.get_stream_playback() as AudioStreamGeneratorPlayback


# Fruscio della lama: rumore con un passa-basso che si apre, a campana
static func whoosh(out: AudioStreamGeneratorPlayback, length: float, cut_from: float, cut_to: float, amp: float) -> void:
	var frames := int(MIX * length)
	if out == null or out.get_frames_available() < frames:
		return
	var low := 0.0
	for i in range(frames):
		var t := float(i) / float(frames)
		var k := clampf(TAU * lerpf(cut_from, cut_to, t) / MIX, 0.0, 1.0)
		low += (randf_range(-1.0, 1.0) - low) * k
		var s := low * sin(t * PI) * amp * 2.0
		out.push_frame(Vector2(s, s))


# Colpo, passo o rintocco: toni che si spengono, con un po' di rumore sopra
static func ring(out: AudioStreamGeneratorPlayback, length: float, freqs: Array, amp: float, noise: float, decay: float) -> void:
	var frames := int(MIX * length)
	if out == null or out.get_frames_available() < frames:
		return
	for i in range(frames):
		var t := float(i) / MIX
		var s := 0.0
		for f: float in freqs:
			s += sin(TAU * f * t)
		s = (s / freqs.size() * amp + randf_range(-1.0, 1.0) * noise) * exp(-t * decay)
		out.push_frame(Vector2(s, s))
