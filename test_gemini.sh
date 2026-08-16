#!/bin/bash
# Gemini (Google AI Studio) capability test for the STT-correction pipeline.
# Run with VPN ON if your network filters Google API hosts.
#
# Usage:
#   ./test_gemini.sh                    # connectivity check only
#   ./test_gemini.sh YOUR_API_KEY       # full test
#   GEMINI_API_KEY=... ./test_gemini.sh
#   GEMINI_MODEL=gemini-2.5-flash ./test_gemini.sh YOUR_API_KEY
#
# The full test runs a 19-line fixture TWICE: once asking for JSON output
# (what the app uses today) and once asking for PLAIN TEXT (one line per
# input line, no JSON). Both modes get an automatic line-count check,
# because the app maps corrections back to lines by position.
# No python needed - pure bash. Key never written to disk.

set -u

KEY="${1:-${GEMINI_API_KEY:-}}"
MODEL="${GEMINI_MODEL:-gemini-2.5-flash-lite}"
BASE="https://generativelanguage.googleapis.com/v1beta/openai"
EXPECTED=19

cleanup() { rm -f /tmp/gemini_req_*.json /tmp/gemini_resp_*.txt; }
trap cleanup EXIT

echo "=== 1) TLS / connectivity probe ==="
for host in "https://generativelanguage.googleapis.com" "https://www.googleapis.com" "https://www.gstatic.com"; do
  code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "$host")
  case "$code" in
    000) status="BLOCKED (handshake failed)" ;;
    404|403) status="TLS OK (HTTP $code is normal for the bare host)" ;;
    *) status="reachable" ;;
  esac
  echo "  $host -> HTTP $code  [$status]"
done

if [ -z "$KEY" ]; then
  echo
  echo "No API key given - connectivity check only."
  echo "Re-run with a key:  ./test_gemini.sh YOUR_API_KEY"
  exit 0
fi

echo
echo "=== 2) Model reachability ==="
code=$(curl -s -o /tmp/gemini_models.json -w "%{http_code}" --max-time 15 \
  -H "Authorization: Bearer $KEY" "$BASE/models")
echo "  GET /models -> HTTP $code"
if [ "$code" = "200" ]; then
  grep -q "$MODEL" /tmp/gemini_models.json \
    && echo "  OK: $MODEL is available" \
    || echo "  WARN: $MODEL not listed (may still work via direct call)"
fi
rm -f /tmp/gemini_models.json

SYSTEM_CORE='You are the STT-correction stage of a church presentation app. A pastor preaches and reads the Bible aloud; each input line is raw speech-to-text output containing mishearings, dropped words, and broken grammar. Your ONLY job is to repair the transcript so it reflects what the pastor actually said. Rules: (1) CHANGE NOTHING unless the line is wrong: if a line is already fluent, grammatical, and makes sense as-is, return it VERBATIM - no rewording, no improvement, no style changes. Most lines should come back unchanged. Only act when a line is misheard, incorrect, or incomplete, and make the minimal edit that repairs it. (2) Misheard words map to biblical vocabulary: farmer mint/farm a mint/farmament = firmament; have a cook = Habakkuk; milk is a deck/mel keys a deck = Melchizedek; so called = saw God; tester mint = testament; gas pill/gossip = gospel; a possel = an apostle; the law = the Lord (the law is my shepherd means the Lord is my shepherd); gets a many/get sem a knee = Gethsemane; pair a bull = parable; pony us = Pontius; zacky us/za key us = Zacchaeus; fairies = Pharisees; sad you sees = Sadducees; a fossil = an apostle; sign eye/sine eye = Sinai; sigh on = Zion; know less = knowledge; sink = think. (3) NEVER add KJV archaisms (thy, thou, thee, thine, ye, hath, doth, saith, unto, whence, begat) to a line that does not already contain them. Preserve the speaker register: a sentence said in modern English stays modern English - the line: Release your worries. must come back exactly: Release your worries. If the input already contains archaic forms, keep them; do not add more. (4) Preserve book names, chapter/verse numbers, and proper names exactly. (5) Do NOT add scripture that was not said, and do not paraphrase or improve the wording - only repair recognition and grammar. (6) If a line is a fragment that continues the previous line, keep it a fragment; never merge or reorder lines.'

# 19 lines. Expected: 1 stays verbatim; 2-3 fragments stay; 4 so called->saw God;
# 5 farmer mint->firmament; 6 have a cook->Habakkuk; 7 the law->the Lord;
# 8 a pair a bull->parable; 9 pony us->Pontius; 10 zacky us->Zacchaeus;
# 11 milk is a deck->Melchizedek; 12 gas pill->gospel; 13 possel->apostle;
# 14-15 archaic KJV stays EXACTLY; 16 Romans preserved; 17-18 Mark/3 22 kept
# separate; 19 quoted speech keeps its words.
USER_CONTENT='Release your worries.\nGod\npromised never to flood again.\nJacobs so called face to face\nfarmer mint was made by the word of God\nhave a cook chapter three verse sixteen\nthe law is my shepherd i shall not want\nhe told a pair a bull about the good samaritan\npony us pilate asked jesus are you the king of the jews\nzacky us climbed a sycamore tree\nmilk is a deck met abraham\nthe gas pill was preached to the whole world\na possel told him the good news\nthou shalt not steal\nand he spake unto them saying\npaul wrote to the romans about justification by faith\nMark\n3 22\nhe said i am the way the truth and the life'

run_mode() {
  # $1 label, $2 mode(json|plain), $3 request file, $4 response file
  echo
  echo "=== $1 ==="
  resp=$(curl -s --max-time 40 \
    -H "Authorization: Bearer $KEY" \
    -H "Content-Type: application/json" \
    -d @"$3" -w "\n---\nHTTP %{http_code}" \
    "$BASE/chat/completions")
  if [ $? -ne 0 ] || ! echo "$resp" | grep -q '"choices"'; then
    echo "  REQUEST FAILED"
    echo "$resp" | tail -c 600
    return
  fi
  echo "$resp" | grep -o 'HTTP [0-9]*' | tail -1 | sed 's/^/  /'
  echo "$resp" | sed '/^---$/,$d' > "$4"

  # Extract the model content from the JSON response (pure bash).
  content=$(sed -n 's/.*"content":"\(.*\)","role".*/\1/p' "$4" \
    | sed 's/\\n/\n/g; s/\\"/"/g')
  echo "  --- model output ---"
  printf '%s\n' "$content"

  if [ "$2" = "json" ]; then
    # Count array elements: quoted strings in the (unescaped) array.
    count=$(printf '%s\n' "$content" | grep -o '"[^"]*"' | wc -l | tr -d ' ')
  else
    # Plain text: count non-empty lines.
    count=$(printf '%s\n' "$content" | sed '/^[[:space:]]*$/d' | wc -l | tr -d ' ')
  fi
  if [ "$count" = "$EXPECTED" ]; then v="MATCH"; else v="MISMATCH"; fi
  echo "  --- line count: $count (expected $EXPECTED) -> $v"
}

make_request() {
  # $1 request file, $2 output-format rule
  cat > "$1" <<EOF
{
  "model": "$MODEL",
  "temperature": 0,
  "max_tokens": 2048,
  "messages": [
    {"role": "system", "content": "$SYSTEM_CORE $2"},
    {"role": "user", "content": "$USER_CONTENT"}
  ]
}
EOF
}

make_request /tmp/gemini_req_json.json \
  'Output ONLY a JSON array of strings, exactly one element per input line, in the same order. No commentary, no markdown fences, no line numbers.'
make_request /tmp/gemini_req_plain.json \
  'Output ONLY plain text: exactly one line per input line, in the same order. No JSON, no markdown, no line numbers, no bullets, no prefixes, no commentary. The number of output lines must equal the number of input lines.'

run_mode "3) Correction test - JSON mode"     json  /tmp/gemini_req_json.json  /tmp/gemini_resp_json.txt
run_mode "4) Correction test - plain-text mode" plain /tmp/gemini_req_plain.json /tmp/gemini_resp_plain.txt

echo
echo "---"
echo "MATCH on both = Gemini is production-ready. If plain-text mode is also"
echo "reliable, we can drop JSON parsing in the app entirely."
