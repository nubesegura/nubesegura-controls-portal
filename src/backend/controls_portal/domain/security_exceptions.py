"""Records of the exceptions to the controls, with the fields each source requires."""

from controls_portal.domain import fields as f

_COMMON: dict[str, f.Check] = {
    "source": f.one_of("hook", "checkov"),
    "control_id": f.is_control_id,
    "reason": f.is_text,
    "expires_on": f.is_date,
}
_HOOK: dict[str, f.Check] = {
    **_COMMON,
    "account_id": f.matching(r"\d{12}"),
    "region": f.is_region,
    "stack_name": f.is_text,
    "scope": f.one_of("resource", "stack"),
    "created_at": f.is_timestamp,
    "created_by": f.is_text,
}
_CHECKOV: dict[str, f.Check] = {
    **_COMMON,
    "repo": f.matching(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+"),
    "branch": f.is_text,
}


EXCEPTION_FIELDS = frozenset(_HOOK) | frozenset(_CHECKOV) | {"logical_id", "resource"}


def exception_problem(record: object, source: str) -> str | None:
    if isinstance(record, dict) and record.get("source") != source:
        return "invalid field: source"
    if source == "checkov":
        return f.first_problem(record, _CHECKOV, {"resource": f.is_text})
    problem = f.first_problem(record, _HOOK, {"logical_id": f.is_text})
    if problem is None and isinstance(record, dict) and (record["scope"] == "resource") != ("logical_id" in record):
        return "invalid field: logical_id"
    return problem
