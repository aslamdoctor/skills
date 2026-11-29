D="$BATS_TEST_DIRNAME/../../skills/social-templates"
ROOT="$BATS_TEST_DIRNAME/../.."

@test "frontmatter_name" {
	[ "$(sed -n 2p "$D/SKILL.md")" = "name: social-templates" ]
	rg -q '^description: ' "$D/SKILL.md"
}

@test "skill_links_every_reference" {
	for f in introduce-yourself share-what-you-know share-what-happened celebrate-a-win take-a-position start-a-conversation put-someone-else-forward announce-something; do
		rg -qF "references/$f.md" "$D/SKILL.md"
	done
	rg -qF "references/anti-slop.md" "$D/SKILL.md"
}

@test "skill_has_number_ranges" {
	rg -qF "189-213" "$D/SKILL.md"
	rg -qF "325-358" "$D/SKILL.md"
}

@test "anti_slop_lists_core_bans" {
	for w in delve tapestry "em dash" "Here's the thing"; do
		rg -qiF "$w" "$D/references/anti-slop.md"
	done
}

@test "root_readme_row" {
	rg -qF "[social‑templates](skills/social-templates)" "$ROOT/README.md"
}

@test "no_em_dashes_in_skill_files" {
	run rg -q '—' "$D/SKILL.md" "$D/README.md" "$D/references/anti-slop.md"
	[ "$status" -eq 1 ]
}

@test "handles_prompt_style_templates" {
	rg -qi 'prompt-style' "$D/SKILL.md"
	rg -qi 'write prose' "$D/SKILL.md"
}

@test "unfilled_slot_keeps_name_drops_examples" {
	rg -qF '`[what: videos about budget travel, ...]` becomes `[what]`' "$D/SKILL.md"
}

@test "instruction_lines_go_to_attach_note" {
	rg -qF 'Attach a screenshot' "$D/SKILL.md"
	rg -qF 'Attach: <' "$D/SKILL.md"
}
