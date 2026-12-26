# Shared cases

`registration.json` is read by the Python tests and by the Flutter tests (from `src/frontend`, at
`../../tests/cases/registration.json`), so both apply the same rules. The API is in `docs/openapi.yaml`. All values are
fake. The file is ASCII; other characters are written as JSON escapes, one of them a lone surrogate on purpose.

| Key | Content |
|---|---|
| `context` | `today` and `max_days` used by `requests` and `duplicates`; `stack_controls`; `controls`, a reduced catalog (ID, engines, Regions) from which each suite builds its own records |
| `bases` | Valid request bodies of `POST /api/exception-registrations` |
| `requests` | Body = the `base`, with the keys of `set` replaced or added and those of `remove` taken out |
| `stack_names` | `sent` as typed; `stored` after the StackSet rule, or the `problem` of `stack_name` |
| `dates` | `value` of `expires_on` with its own `today` and `max_days`: `days` covered, or the `problem` |
| `durations` | Website only: the quick durations offered, in order, with the date each one fills in |
| `duplicates` | A candidate body against one `existing` record of `GET /api/exceptions` |

## `requests`

- `errors`: every problem expected, as `field` and `problem`; compare without order. Empty means valid.
- `normalized`: values that differ from, or must survive unchanged from, what was sent. A field not named stays as sent.
- `warnings`: `every_branch`, `every_resource`, shown by the website.
- `server_only`: the form cannot produce this body; the website tests skip it.
- A valid Checkov case also fixes the entry: read with a YAML parser, it is a list of one item with `repo`, `branch`,
  `control` (the `control_id`), `resource` (only when sent), `reason` and `expires` (the `expires_on`), all text and
  equal to the normalized values.

## Rules the values assume

- Lengths count Unicode code points (in Dart, `runes`, not `length`).
- Only `reason` is trimmed: tab, line feed, carriage return and category Zs. Do not use the default trim of a language.
- Digits and letters are ASCII in every field but `reason`.
- A `reason` needs at least one visible character: a code point of category L, N, P or S other than U+115F, U+1160,
  U+2800, U+3164 and U+FFA0. Without one it is `hidden_character`, also when it is short; an empty one is `required`.
- A `resource` of only spaces is `format`.
- `repo` is `owner/name`, each of 1 to 100 of `A-Z a-z 0-9 _ . -`, and neither of them `.` or `..`.
- Months are calendar months; a day that does not exist becomes the last day of that month. A quick duration is offered
  only when its date is not after `today` + `max_days`. `maximum` takes the place of `6_months` when that one is not
  offered.
- Duplicates: the key of a hook is account, Region, stack (after the StackSet rule), control and logical ID; of Checkov,
  repository ignoring case, branch, control and resource. A record is active through its `expires_on`. Results:
  `duplicate` (with the existing date), `replaces_expired`, `new`. The server checks hooks with real data; the website
  checks Checkov, and everything in sample mode.
