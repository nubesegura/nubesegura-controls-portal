# Sample data

All values are fake. `catalog/` and `exceptions/` are apart, so that each function carries only its own.
These files are the **sample form**, not the published format of `schemas/`:

- Every envelope carries `"sample": true`. The schemas accept no unknown field, so a publication of a sample is rejected.
- Exception records carry `expires_in_days` (integer, negative when already expired) instead of `expires_on`.
  Whoever loads a sample removes `sample` and replaces each offset with `expires_on` = today (UTC) plus that many days.

A control appears with both engines when both catalog files carry its ID.
