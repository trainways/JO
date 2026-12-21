extends RefCounted
## Common markdown support: to_bbcode() for RichTextLabel bubbles,
## to_plain() for plain Labels (user messages stay right/left flush text).

static func to_bbcode(text: String) -> String:
	var out := text
	# Fenced code blocks first.
	var re := RegEx.new()
	re.compile("```\\n?([\\s\\S]*?)```")
	out = re.sub(out, "[code]$1[/code]", true)
	# Inline code.
	re.compile("`([^`\\n]+)`")
	out = re.sub(out, "[code]$1[/code]", true)
	# Links [text](url).
	re.compile("\\[([^\\]]+)\\]\\(([^)\\s]+)\\)")
	out = re.sub(out, "[url=$2]$1[/url]", true)
	# Bold **x** / __x__.
	re.compile("\\*\\*([^*\\n]+)\\*\\*|__([^_\\n]+)__")
	out = re.sub(out, "[b]$1$2[/b]", true)
	# Italic *x* / _x_ (not inside words for _).
	re.compile("(?<![\\w])\\*([^*\\n]+)\\*(?![\\w])|(?<![\\w])_([^_\\n]+)_(?![\\w])")
	out = re.sub(out, "[i]$1$2[/i]", true)
	# Strike ~~x~~.
	re.compile("~~([^~\\n]+)~~")
	out = re.sub(out, "[s]$1[/s]", true)
	# Headings # .. ###.
	re.compile("(?m)^#{1,3}\\s+(.+)$")
	out = re.sub(out, "[b]$1[/b]", true)
	# Unordered lists - / * -> bullet.
	re.compile("(?m)^[-*]\\s+")
	out = re.sub(out, "• ", true)
	return out

static func to_plain(text: String) -> String:
	var out := text
	var re := RegEx.new()
	re.compile("```\\n?([\\s\\S]*?)```")
	out = re.sub(out, "$1", true)
	re.compile("`([^`\\n]+)`")
	out = re.sub(out, "$1", true)
	re.compile("\\[([^\\]]+)\\]\\(([^)\\s]+)\\)")
	out = re.sub(out, "$1 ($2)", true)
	re.compile("\\*\\*([^*\\n]+)\\*\\*|__([^_\\n]+)__")
	out = re.sub(out, "$1$2", true)
	re.compile("(?<![\\w])\\*([^*\\n]+)\\*(?![\\w])|(?<![\\w])_([^_\\n]+)_(?![\\w])")
	out = re.sub(out, "$1$2", true)
	re.compile("~~([^~\\n]+)~~")
	out = re.sub(out, "$1", true)
	re.compile("(?m)^#{1,3}\\s+")
	out = re.sub(out, "", true)
	return out
