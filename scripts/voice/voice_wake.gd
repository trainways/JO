extends RefCounted
## The wake gate — a port of the iq-voice `wake` policy core.
##
## Configured keyword spotting over a TRANSCRIPT (JO has no acoustic KWS model,
## so the session transcribes short snippets and asks this). Two tiers, one law
## each, neither launders the other:
##  - EXACT: case-folded, punctuation/space-insensitive token equality.
##  - PHONETIC: Soundex equivalence per token — vowel-blind ("hay" == "hey"),
##    consonant-strict, initial-immune (Soundex keeps the first letter).
##
## Default wake word: "hey". Both sides of every comparison ride the SAME
## tokenizer face (the symmetry law).

const DEFAULT_WORDS := ["hey"]

var words: Array = DEFAULT_WORDS.duplicate()
## Strict-verification floor (0..1) for the detection stage; a detection below
## it is never a silent wake. (Acoustic seats only; text wakes bypass it.)
var verify_floor := 0.7

func set_words(new_words: Array) -> void:
	var cleaned := []
	for w in new_words:
		var s := String(w).strip_edges().to_lower()
		if not s.is_empty():
			cleaned.append(s)
	words = cleaned if not cleaned.is_empty() else DEFAULT_WORDS.duplicate()

## Does `text` contain any configured wake phrase (contiguous, exact or
## phonetic per token)? Blank never matches.
func matches(text: String) -> bool:
	var cand := _tokens(text)
	if cand.is_empty():
		return false
	for w in words:
		var pat := _tokens(String(w))
		if pat.is_empty():
			continue
		if _contains_sequence(cand, pat):
			return true
	return false

func _contains_sequence(cand: Array, pat: Array) -> bool:
	if pat.size() > cand.size():
		return false
	for i in range(cand.size() - pat.size() + 1):
		var ok := true
		for j in range(pat.size()):
			if not _token_eq(cand[i + j], pat[j]):
				ok = false
				break
		if ok:
			return true
	return false

func _token_eq(a: String, b: String) -> bool:
	if a == b:
		return true
	var sa := _soundex(a)
	var sb := _soundex(b)
	return not sa.is_empty() and sa == sb

## Wake-comparison tokenizer: lowercase, every non-alphanumeric becomes a
## separator, split on runs. ONE face for both sides (the symmetry law).
func _tokens(s: String) -> Array:
	var lowered := s.to_lower()
	var buf := ""
	var out := []
	for i in lowered.length():
		var c := lowered[i]
		if c >= "a" and c <= "z" or c >= "0" and c <= "9":
			buf += c
		else:
			if not buf.is_empty():
				out.append(buf)
				buf = ""
	if not buf.is_empty():
		out.append(buf)
	return out

## American Soundex over one token's ASCII letters: the initial is KEPT
## (cross-initial collision impossible), then bfpv=1 · cgjkqsxz=2 · dt=3 ·
## l=4 · mn=5 · r=6; aeiouy RESET; h/w neutral. Adjacent same-code letters
## collapse unless a vowel separated them; at most three digits, zero-padded.
## A token with no letters codes EMPTY (never equal).
func _soundex(tok: String) -> String:
	var t := ""
	for i in tok.length():
		var c := tok[i]
		if c >= "a" and c <= "z":
			t += c
	if t.is_empty():
		return ""
	var first := t[0]
	var codes := []
	var prev_code := ""
	var prev_was_vowel := true
	for i in range(1, t.length()):
		var c := t[i]
		var code := _soundex_code(c)
		var is_vowel := c == "a" or c == "e" or c == "i" or c == "o" or c == "u" or c == "y"
		if not is_vowel:
			if code != prev_code or not prev_was_vowel:
				codes.append(code)
		prev_code = code
		prev_was_vowel = is_vowel
		if codes.size() >= 3:
			break
	var digits := ""
	for cd in codes:
		digits += cd
	while digits.length() < 3:
		digits += "0"
	return first.to_upper() + digits.substr(0, 3)

func _soundex_code(c: String) -> String:
	match c:
		"b", "f", "p", "v":
			return "1"
		"c", "g", "j", "k", "q", "s", "x", "z":
			return "2"
		"d", "t":
			return "3"
		"l":
			return "4"
		"m", "n":
			return "5"
		"r":
			return "6"
		_:
			return ""
