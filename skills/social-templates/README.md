# Social Templates

An agent skill that writes a social post from a one-line idea. It picks one of 358 fill-in-the-blank templates, fills it with your details, then checks it against an anti-slop list so it doesn't sound AI-written. It works for any platform and any brand.

```
/social-templates "shipped dark mode after 3 months of requests"
/social-templates list celebrate a win
/social-templates use 112
```

## What you get

A plain-text post ready to paste, plus a line naming the template it used and two alternatives you can switch to. If it needs details you didn't give, it asks for all of them at once.

## Categories

| Category | Templates |
|---|---|
| Introduce yourself | 21 |
| Share what you know | 89 |
| Share what happened | 78 |
| Celebrate a win | 25 |
| Take a position | 41 |
| Start a conversation | 40 |
| Put someone else forward | 30 |
| Announce something | 34 |

Each category lives in its own file under `references/`, so a run only loads the one it needs.

## Install

```bash
npx skills add aslamdoctor/skills --skill social-templates
```
