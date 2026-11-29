R="$BATS_TEST_DIRNAME/../../skills/social-templates/references"

FILES="introduce-yourself:21 share-what-you-know:89 share-what-happened:78 celebrate-a-win:25 take-a-position:41 start-a-conversation:40 put-someone-else-forward:30 announce-something:34"

headings() { rg -c '^## [0-9]+\. ' "$1" || echo 0; }

@test "eight_category_files_exist" {
	for pair in $FILES; do
		[ -f "$R/${pair%%:*}.md" ]
	done
}

@test "total_template_count_is_358" {
	total=0
	for pair in $FILES; do
		total=$((total + $(headings "$R/${pair%%:*}.md")))
	done
	[ "$total" -eq 358 ]
}

@test "per_file_counts_match" {
	for pair in $FILES; do
		[ "$(headings "$R/${pair%%:*}.md")" -eq "${pair##*:}" ]
	done
}

@test "numbers_are_1_to_358_unique" {
	got=$(for pair in $FILES; do rg -o '^## ([0-9]+)\. ' -r '$1' "$R/${pair%%:*}.md"; done | sort -n | tr '\n' ' ')
	want=$(seq 1 358 | tr '\n' ' ')
	[ "$got" = "$want" ]
}

@test "every_entry_has_a_fenced_template" {
	for pair in $FILES; do
		f="$R/${pair%%:*}.md"
		[ "$(rg -c '^```text$' "$f")" -eq "$(headings "$f")" ]
	done
}

@test "curly_apostrophe_preserved" {
	rg -qxF "I realized it's been a while since I properly introduced myself, so here goes." "$R/introduce-yourself.md"
	rg -qxF "Tell your audience who you are, what you create content about, and who it’s for." "$R/introduce-yourself.md"
}

@test "numbers_in_correct_file" {
	[ "$(rg -m1 -o '^## [0-9]+\.' "$R/share-what-happened.md")" = "## 111." ]
	[ "$(rg -o '^## [0-9]+\.' "$R/announce-something.md" | tail -1)" = "## 358." ]
}
