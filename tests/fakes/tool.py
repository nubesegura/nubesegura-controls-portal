#!/usr/bin/env python3
"""Stands for `aws`, `sam` and `gh` in the tests of the deployment. The answers come from the file FAKE_STATE, where
every call is also recorded. Its answers hold the values of LEAKS, which must never reach a log."""

import json
import os
import sys
from pathlib import Path

LEAKS = ["123456789012", "arn:aws:", "owner@example.com", "bckt-private"]
ARN = "arn:aws:cloudformation:us-east-2:123456789012:owner@example.com/bckt-private"

tool, args = Path(sys.argv[0]).name, sys.argv[1:]
path = Path(os.environ["FAKE_STATE"])
state = json.loads(path.read_text())
state["calls"].append([tool, *args])
path.write_text(json.dumps(state))


def option(name: str) -> str:
    return args[args.index(name) + 1]


def save() -> None:
    path.write_text(json.dumps(state))


def fail(message: str) -> None:
    print(f"An error occurred (ValidationError): {message} {ARN}", file=sys.stderr)
    sys.exit(255)


if tool == "sam":
    print(f"Uploading to {ARN}")
    Path(option("--output-template-file")).write_text("Resources: {}\n")
elif tool == "gh":
    print(state["head"] if args[1].endswith("commits/main") else json.dumps({"workflow_runs": state["runs"]}))
elif args[0] == "ssm":
    print("bckt-private")
elif args[0] == "s3":
    pass
else:
    operation, name = args[1], option("--stack-name")
    stack = state["stacks"].get(name)
    key = f"{name}/{option('--change-set-name')}" if "--change-set-name" in args else ""
    if operation == "describe-stacks":
        if stack is None:
            fail(f"Stack with id {name} does not exist")
        query = option("--query")
        if "StackStatus" in query:
            # The read that the test asks to fail, counted per stack.
            reads = state.setdefault("reads", {})
            reads[name] = reads.get(name, 0) + 1
            save()
            if state.get("failing_read") == [name, reads[name]]:
                fail("Rate exceeded")
            print(stack["status"])
        elif "ParameterKey==" in query:
            print(stack["parameters"]["DistributionId"])
        elif "ParameterKey" in query:
            print(json.dumps(list(stack["parameters"])))
        elif state.get("failing_outputs") == name:
            fail("Rate exceeded")
        elif stack.get("no_outputs"):
            print("null")
        else:
            outputs = [{"OutputKey": "DistributionId", "OutputValue": state["distribution"]}]
            if stack.get("certificate"):
                outputs.append({"OutputKey": "SiteCertificateArn", "OutputValue": ARN})
            print(json.dumps(outputs))
    elif operation == "create-change-set":
        passed = json.loads(Path(option("--parameters").removeprefix("file://")).read_text())
        state["sets"][key] = {"type": option("--change-set-type"), "parameters": passed}
        if stack is None:
            state["stacks"][name] = {"status": "REVIEW_IN_PROGRESS", "parameters": {}}
        save()
        print(ARN)
    elif operation == "describe-change-set":
        if key not in state["sets"]:
            fail("ChangeSet does not exist")
        changes = state["changes"].get(name, [])
        print(
            json.dumps(
                {
                    "ChangeSetId": ARN,
                    "Status": "CREATE_COMPLETE" if changes else "FAILED",
                    "StatusReason": "" if changes else "The submitted information didn't contain changes.",
                    "ExecutionStatus": "AVAILABLE" if changes else "UNAVAILABLE",
                    "Parameters": state["sets"][key]["parameters"],
                    "Changes": [{"ResourceChange": {**item, "PhysicalResourceId": ARN}} for item in changes],
                }
            )
        )
    elif operation == "execute-change-set":
        if state.get("execution_fails") in (True, name):
            fail("cannot execute")
        passed = state["sets"].pop(key)["parameters"]
        stack.pop("no_outputs", None)
        stack["status"] = "UPDATE_COMPLETE"
        stack["parameters"] = {item["ParameterKey"]: item.get("ParameterValue", "kept") for item in passed}
        save()
    elif operation == "update-termination-protection":
        if state.get("protection_refused") == name:
            fail("not authorized")
    elif operation == "describe-stack-events":
        print("Distribution\tCREATE_FAILED")
