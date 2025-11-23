extends Resource
class_name WordDictionary

# ============================================
# WORD DICTIONARY RESOURCE
# ============================================
# This resource contains a dictionary of valid words
# Now uses Dictionary API (https://dictionaryapi.dev) for word validation
# ============================================

## Dictionary API base URL
const DICTIONARY_API_URL = "https://api.dictionaryapi.dev/api/v2/entries/en/"

## Dictionary of valid words (word -> true) - kept as fallback
@export var words: Dictionary = {}

func _init() -> void:
	# Initialize with common words as fallback
	words = _get_default_words()

func _get_default_words() -> Dictionary:
	return {
		# 2-letter words
		"at": true, "be": true, "do": true, "go": true, "he": true, "if": true,
		"in": true, "is": true, "it": true, "me": true, "my": true, "no": true,
		"of": true, "on": true, "or": true, "so": true, "to": true, "up": true,
		"we": true, "an": true, "as": true, "by": true,
		
		# 3-letter words
		"cat": true, "dog": true, "bat": true, "rat": true, "hat": true,
		"mat": true, "sat": true, "eat": true, "tea": true, "sea": true,
		"bee": true, "see": true, "the": true, "and": true, "for": true,
		"are": true, "but": true, "not": true, "you": true, "all": true,
		"can": true, "had": true, "her": true, "was": true, "one": true,
		"our": true, "out": true, "day": true, "get": true, "has": true,
		"him": true, "his": true, "how": true, "man": true, "new": true,
		"now": true, "old": true, "two": true, "way": true, "who": true,
		"boy": true, "did": true, "its": true, "let": true, "put": true,
		"say": true, "she": true, "too": true, "use": true, "word": true,
		
		# 4-letter words
		"game": true, "play": true, "time": true, "like": true, "love": true,
		"good": true, "well": true, "make": true, "take": true, "come": true,
		"give": true, "look": true, "find": true, "work": true, "help": true,
		"keep": true, "know": true, "live": true, "move": true, "need": true,
		"open": true, "read": true, "seem": true, "show": true, "start": true,
		"think": true, "turn": true, "walk": true, "want": true, "watch": true,
		"write": true, "bring": true, "build": true, "carry": true, "catch": true,
		"check": true, "close": true, "cover": true, "cross": true, "dance": true,
		"dream": true, "drink": true, "drive": true, "enjoy": true, "enter": true,
		"fight": true, "finish": true, "follow": true, "forget": true, "happen": true,
		"listen": true, "matter": true, "notice": true, "number": true, "people": true,
		"person": true, "please": true, "pretty": true, "really": true, "remember": true,
		"return": true, "second": true, "should": true, "simple": true, "speak": true,
		"spell": true, "spend": true, "stand": true, "still": true, "story": true,
		"study": true, "teach": true, "thank": true, "their": true, "there": true,
		"these": true, "thing": true, "those": true, "three": true, "through": true,
		"today": true, "together": true, "tomorrow": true, "understand": true, "until": true,
		"usually": true, "water": true, "where": true, "which": true, "while": true,
		"world": true, "would": true, "young": true, "your": true, "rose": true,
		
		# 5-letter words
		"about": true, "above": true, "across": true, "after": true, "again": true,
		"almost": true, "along": true, "also": true, "always": true, "among": true,
		"around": true, "below": true, "beside": true, "beyond": true, "inside": true,
		"under": true,
		
		# 6+ letter words
		"against": true, "already": true, "although": true, "because": true, "become": true,
		"before": true, "behind": true, "between": true, "during": true, "except": true,
		"instead": true, "outside": true, "toward": true, "within": true, "without": true,
	}

## Get Dictionary API URL for a word
static func get_api_url(word: String) -> String:
	return DICTIONARY_API_URL + word.to_lower()

## Parse definition from API response
## Returns a dictionary with: {valid: bool, definition: String, word: String}
static func parse_api_response(response_body: String) -> Dictionary:
	var result = {
		"valid": false,
		"definition": "",
		"word": "",
		"phonetic": ""
	}
	
	if response_body.is_empty():
		return result
	
	var json = JSON.new()
	var parse_error = json.parse(response_body)
	
	if parse_error != OK:
		return result
	
	var data = json.data
	
	# Check if it's an error response
	if data is Dictionary and data.has("title") and data.get("title") == "No Definitions Found":
		return result
	
	# Check if it's an array of entries
	if not data is Array or data.is_empty():
		return result
	
	var entry = data[0] as Dictionary
	if not entry:
		return result
	
	result["valid"] = true
	result["word"] = entry.get("word", "")
	result["phonetic"] = entry.get("phonetic", "")
	
	# Get the first definition from the first meaning
	var meanings = entry.get("meanings", [])
	if meanings.size() > 0:
		var first_meaning = meanings[0] as Dictionary
		if first_meaning:
			var definitions = first_meaning.get("definitions", [])
			if definitions.size() > 0:
				var first_def = definitions[0] as Dictionary
				if first_def:
					result["definition"] = first_def.get("definition", "")
	
	return result

## Check if a word is valid (fallback to local dictionary)
func is_valid_word(word: String) -> bool:
	return words.has(word.to_lower())

## Get all valid words
func get_all_words() -> Array:
	return words.keys()
