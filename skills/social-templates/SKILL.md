---
name: social-templates
description: "Writes a social media post from a one-line idea using a library of 358 proven fill-in-the-blank templates in 8 categories (introduce yourself, share what you know, share what happened, celebrate a win, take a position, start a conversation, put someone else forward, announce something), then runs an anti-slop pass so it doesn't read AI-written. Not tied to any platform or brand. Use when the user says 'social-templates', 'write a post about', 'craft a post', 'social post from a template', 'quick post', 'list templates', or 'use template <n>'."
---

# Social Templates

Turn a rough idea into a finished post using a proven template. Plain text, any platform.

## Categories

Pick one category, then read only its file. Never load all files.

| Category | Use when the user wants to | File | Numbers |
|---|---|---|---|
| Introduce yourself | say who they are, what they make, who it's for, why they do it | `references/introduce-yourself.md` | 1-21 |
| Share what you know | teach, give a tip, explain how they do something, share a lesson or resource | `references/share-what-you-know.md` | 22-110 |
| Share what happened | tell a story, admit a mistake, reflect on a lesson or mindset shift, review what did or didn't work | `references/share-what-happened.md` | 111-188 |
| Celebrate a win | mark a milestone, a launch result, an anniversary, a personal or team win | `references/celebrate-a-win.md` | 189-213 |
| Take a position | give an opinion, push back on common advice, defend a rule, stance or tool choice | `references/take-a-position.md` | 214-254 |
| Start a conversation | ask the audience something, run a poll, invite stories or feedback | `references/start-a-conversation.md` | 255-294 |
| Put someone else forward | thank, shout out, recommend or feature another person or business | `references/put-someone-else-forward.md` | 295-324 |
| Announce something | launch, release, event, offer, opening, change or news | `references/announce-something.md` | 325-358 |

## Workflow

1. **Pick a category** from the idea. If two fit equally, pick one and say why in one line. If none fits well, use the nearest and say so. Still write the post.
2. **Read that one file.**
3. **Shortlist 2 or 3 templates** whose description matches the idea best. Use the best one.
4. **Fill every slot** (`[name: examples]`) from what the user said. The text after the colon is examples for you, never copy it into the post.
   - If slots can't be inferred, ask once, listing all the missing ones in one message. Do not ask one at a time.
   - If the user skips a slot or says "just write it", leave the slot name only, with the examples removed: `[what: videos about budget travel, ...]` becomes `[what]`.
   - **Instruction lines** like `[Attach a screenshot of the prompt, workflow or settings]` or `[Film the machine in use]` are notes for the user, not post text. Leave them out of the post and list them under it as `Attach: <what to attach>`.
   - **Prompt-style templates** (about 20 of them, e.g. #4, #65, #193) have no `[...]` slots. They're a short list of things to think about, not post text. Treat the list as a brief: ask for the facts it calls for if the user hasn't given them, then write prose. Never output the bullets themselves.
5. **Run the anti-slop pass**: read `references/anti-slop.md` and fix every line that fails, including em dashes that came from the template.
6. **Output**:

   ````
   ```text
   <the post>
   ```
   Attach: <only if the template had an instruction line>
   Used: <Category> #<n> <title> · Alternatives: #<a>, #<b>
   ````

   The user can then say "use #<a> instead" or "make it shorter".

## Browse

- `list`: show the Categories table above (category, use when, numbers).
- `list <category>`: read that file and show a markdown table of number, title and description for every template in it.
- `use <n>`: find the file from the Numbers column (not from whatever was listed last), read it, and fill template #n with the workflow above from step 4. If n is outside 1-358, say the valid range is 1-358 and offer `list`.

## Writing rules

- Keep the template's sentence shape and order. Adjust grammar so the filled slots read naturally.
- Plain text. No emoji, hashtags or platform formatting unless the user asks.
- One post by default. Write variants only when asked.
- Never invent facts, numbers, names or quotes.
- If the user asks for a platform (LinkedIn, X), only adjust length and line breaks. Platform strategy belongs to other skills.
