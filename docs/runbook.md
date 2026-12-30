# Runbook - Controls Portal

How to set up, deploy, roll back and rebuild the portal. Values in `<angle brackets>` are found in the AWS or GitHub
console; never write them into this repository, an issue or a workflow log.

| Stack | Region | Content |
|---|---|---|
| `stk-useast2-ctrlportal-app-org` | us-east-2 | Site, login, API and its certificate, functions, data bucket, alarms, budget |
| `stk-useast1-ctrlportal-edge-org` | us-east-1 | CloudFront access log, download alarm and certificate of the site |

Two workflows deploy, and only on `main`:

- `deploy` runs on every change of `main`. Its build job has no AWS access. Its plan job creates the change sets of both
  stacks, shows what they would change and **executes nothing**.
- `apply` is started by hand with the plan shown by `deploy`. It executes those change sets, publishes the site from the
  artifact of the same `deploy` run and runs the smoke test. It also turns on the termination protection of both stacks,
  and ends in red if that is refused.

In this runbook `<site>` is the value of `SiteDomainName` in `parameters/org.json` and `<api>` is `api.<site>`.

## Manual steps

Do them in the order of this table. Needed before the first deployment: the accounts baseline is deployed in the
account, and its permissions boundary allows the group lookup of the portal in the Identity Store.

| Order | Step | Who and where | When |
|---|---|---|---|
| 1 | **M5** GitHub settings (below) | Owner, GitHub | Before the first push; the environment before the workflow reaches `main` |
| 2 | **M1** Create the SAML application "Controls portal" (below) | Owner, IAM Identity Center console, signed in to the delegated administrator account, us-east-2 | Before the first deployment |
| 3 | **M2** Assign the groups `SecOps`, `Developer-DEV`, `Developer-PR`, `CloudOps-DEV`, `CloudOps-PR`, `FinOps` and `Auditor` to the application | Same | With M1 |
| 4 | **M3** Copy the metadata URL of the application into the secret `SAML_METADATA_URL` | Owner, GitHub | After M1 |
| - | First deployment (below) | `deploy`, then `apply` | |
| 5 | **M6** Confirm the two subscription emails | Owner, mailbox | Right after the first deployment |
| 6 | **M4** Set the audience and the start URL of the application (below) | Same as M1 | After the first deployment, once |

Until M4 is done the login does not work. That is expected.

### M5 - GitHub settings

- Environment `infra`: deployment branches limited to `main`, administrators cannot bypass, **no required reviewer**:
  starting `apply` is the approval. Create it before the workflows reach `main`: a workflow that names a missing
  environment creates it without protection.
- Secrets of the environment `infra`:

  | Secret | Where the value comes from |
  |---|---|
  | `ROLE_ARN` | ARN of the deploy role of the accounts baseline in this account |
  | `ALERT_EMAIL` | Mailbox that receives alarms and budget notices |
  | `SAML_METADATA_URL` | Step M3 |
  | `IDENTITY_STORE_ID` | IAM Identity Center, settings, identity source |
  | `INSTANCE_KEY_ARN` | KMS key of the Identity Center instance |
  | `GROUP_IDS` | One line of JSON that maps each of the seven group names to its group ID, without single quotes: `{"SecOps":"<id>", ...}` |
  | `HOOKS_TABLE_KEY_ARN` | Real data only; with a value the hooks table is connected (see "Real data, one source at a time"). ARN of the KMS key of the hooks exceptions table, `arn:aws:kms:<region>:<account-id>:key/<key-id>`. The owner of the hooks repository delivers it privately once the key exists |
  | `PUBLISHER_SUBJECT` | Real data only. OIDC subject of the `main` branch that publishes with the publisher role, `repo:<org>@<org-id>/<repo>@<repo-id>:ref:refs/heads/main`. The owner of the rules repository delivers it |

  The last two may be missing while `DataMode` is `sample`. Create `PUBLISHER_SUBJECT` before the pull request that
  changes it to `real`: without it that deployment stops before any change in AWS. `HOOKS_TABLE_KEY_ARN` may stay
  missing in real mode: the hooks table is then not connected.

- Secret of the repository: `CHECKOV_RULES_READ_TOKEN` (fine-grained token, only the rules repository, contents read,
  with an expiry date).
- No GitHub variables are needed.
- Findings tracker: secret of the repository `FINDINGS_INGEST_URL`, the address of its reception, delivered privately by
  the owner of the tracker; a secret and never a variable. `findings-report` (gitleaks, pip-audit) and the `report` job
  of `infra-scan` (Checkov) send from `main`, on each push and weekly; they never fail a run, and without the secret
  nothing is sent. GitHub disables the weekly runs of a public repository after 60 days without activity, and with them
  the whole `infra-scan` workflow: enable it again before the next pull request.
- First ruleset of `main`, without bypass: pull request required, no force push, no deletion, and these required status
  checks: `python`, `frontend`, `iac` and `workflows` (workflow `ci`), `custom-rules-scan` (`infra-scan`),
  `Template drift`, `pip-audit`, `gitleaks` and `Dependabot coverage` (`security-scan`). GitHub offers a check after its first run.
  The deployment does not wait for the checks: this rule is what stops a merge with a failed one.
  `custom-rules-scan` needs the rules token, which pull requests of Dependabot and forks do not get, so it fails there:
  bring such an update in through a branch of this repository.
- Second ruleset of `main`: review of the code owners.
- Secret scanning with push protection. Approval for the workflows of every outside contributor. Allow only pinned actions.

### M1 - SAML application

- ACS URL: `https://<LoginDomainPrefix of parameters/org.json>.auth.us-east-2.amazoncognito.com/saml2/idpresponse`.
- Audience: a provisional value; M4 replaces it.
- Subject: `${user:subject}`, format `unspecified`, no other attribute. It sends the user name of Identity Center, which
  the portal looks up exactly. Do not use `${user:preferredUsername}`: it sends the display name, and the login fails
  because Cognito accepts no spaces in a user name.

### M4 - Audience and start URL

The values come from the outputs of the application stack (CloudFormation console, tab Outputs).

- Audience: `urn:amazon:cognito:sp:<UserPoolId>`.
- Application start URL: `https://<DistributionDomainName>/` for the first deployment and after a rebuild;
  `https://<site>/` once the sign-in on `<site>` works (step 6 of "Own address"). The tile of the access portal then
  opens the site, which starts the login itself.

The ACS URL (M1) and the audience do not change with the own address.

### M6 - Subscriptions

In the SNS console, in us-east-2 and in us-east-1, the subscription of `sns-<region>-ctrlportal-alerts-org` must show
**Confirmed**. While it is pending, alarms and budget notices are lost.

## Normal deployment

1. Merge the pull request into `main`.
2. Open the summary of the run of `deploy`. For each stack it lists the logical ID, type, action and replacement of every
   change. Read every row marked **DELETED**, **REPLACED** or **MAY BE REPLACED** before going on. The values of the
   changes are not shown: see them in the CloudFormation console, tab Change sets.
3. Actions, workflow `apply`, "Run workflow" on `main`, with the plan shown at the end of that summary
   (`plan-<commit SHA>-<run number>-<attempt>`). Do it within 7 days, while the artifact of `deploy` exists. A run
   without changes in the stacks is applied the same way: it publishes the site.
4. The run of `apply` must end green. The smoke test checks that the site, `config.json` and `flutter_bootstrap.js`
   answer 200, the site with its security headers, and that both API routes answer 401 without a token. It uses the
   output `SiteAddress`. With `AddressStage` `own` it also waits until the `execute-api` address of the API answers
   403 or 404, and fails with the last status if it does not.
5. Sign in and sign out once. Signing out must come back to the same address, ending in `/?signed-out`. After the
   first deployment, also check that an enabled user of one of the seven groups enters and that a disabled user does
   not. If every request answers 503, look first for a denied `sso-directory` action in the CloudTrail events of the
   function roles.
6. Download the logs of both runs and search them for numbers of 12 digits: `grep -E '[0-9]{12}' <log files>`. Look at
   each match (a commit hash can contain one). If it is an account ID, delete the run and correct the cause before the
   next one.

`apply` refuses a plan when `main` has moved, when there is a newer run of `deploy`, when that run did not succeed or
when a change set is no longer there (executed or replaced). Run `deploy` again ("Run workflow" on `main`, or "Re-run
all jobs" if it is the newest run) and apply the new plan.

Both workflows share one queue with room for one waiting run: a newer one replaces it. An `apply` in the queue can
cancel a pending `deploy`, and the other way round. Start the cancelled one again.

### First deployment

The edge stack needs an output of the application stack, so it cannot be planned while that one does not exist.

1. `deploy` creates the change set of the application stack. The summary says "FIRST DEPLOYMENT" for the edge stack and
   lists its resources. The application stack shows as `REVIEW_IN_PROGRESS` until `apply`.
2. Run `apply`. It creates the application stack, then creates the change set of the edge stack and executes it at once,
   publishes the site and runs the smoke test.
3. Continue with M6 and M4.

An edge stack that failed or is missing later is planned and reviewed as usual.

A file that a new build no longer has is kept until the following deployment, so that a page that is already open still
finds it. A file that keeps its name is overwritten at once: an open page that loads it later gets the new version.

## Real data, one source at a time

A source that is not connected is shown as unavailable, never as an empty list. Its functions log
`source_not_connected`, which raises no alarm. A connected source that fails logs `source_unavailable` and raises it.

| Source | Connected by | What it feeds |
|---|---|---|
| Published documents of the hooks | `hook` or `both` in `ConnectedSources` of `parameters/org.json` | Hook controls |
| Published documents of Checkov | `checkov` or `both` in `ConnectedSources` | Checkov controls and Checkov exceptions |
| Exceptions table of the hooks | The secret `HOOKS_TABLE_KEY_ARN` | Hook exceptions |

`ConnectedSources` is one of `none`, `hook`, `checkov` or `both`, and has no effect with sample data.

**Before the switch.** The owner authorizes it, and all of this is checked:

- The deployment of "Permission of the exceptions function" is applied and its checks passed.
- The live tests of sign-in and access passed, with a user of `SecOps` and with a signed-in user of another listed group,
  who sees the catalog, no exceptions and no "New exception", and gets 403 on both exception routes.
- The other requirements of the task that switches to real data are met.
- The secret `HOOKS_TABLE_KEY_ARN` of the environment `infra` exists only if the hooks exceptions table exists (DynamoDB
  console, us-east-2). The value that the stack already stores is hidden and the workflows cannot clear it: if the secret
  was ever set without the table, stop and ask the owner.

**Switch.** Change `DataMode` to `real` with `ConnectedSources` set to `none`: the publication function exists only with
real data, so nothing is published yet. Until the first source is connected the catalog is unavailable for everybody,
so publish and connect it on the same day.

The hooks table does not depend on `ConnectedSources`. If the secret already has a value, or the stack already stores
one, the table is connected by the switch itself.

**Connect a published source.**

1. Its owner publishes: the catalog, and for Checkov also the copy of the exceptions. The run must end green.
2. Add the source to `ConnectedSources` with a pull request, then `deploy` and `apply`.
3. Sign in and look at the catalog and, for Checkov, at the exceptions. The `data-source` alarm stays quiet.

**Connect the hooks table.** Once the table exists, create the secret `HOOKS_TABLE_KEY_ARN`, then run `deploy` and
`apply`. Read the exceptions list.

**Ways back.**

- A published source: take it out of `ConnectedSources` with a pull request, then `deploy` and `apply`. The stored
  documents stay.
- The hooks table: set `DataMode` to `sample` with a pull request, then `deploy` and `apply`. **Deleting the secret does
  not disconnect the table:** a value that the workflow does not receive keeps what the stack stores. That stored value
  also connects the table again at the next switch to `real`.
- With `sample` the portal shows sample data for every source, and the publications fail until real data is back.
  Before going back, ask each publisher to turn off its publication. The log group of the publication function is deleted
  with it: save what you need from it first.

## Own address

`AddressStage` in `parameters/org.json` moves the portal from the AWS address to `<site>`. Each change is one word in a
pull request into `main`, followed by `deploy` and `apply`. The rollback of `both` and `own` is the previous word;
`prepare` is undone as written under the steps.

Stop, and do not `apply`, if a plan shows the user pool, login domain, identity provider, client, distribution, API or
data bucket as replaced, may be replaced or deleted.

| Stage | `<site>` on CloudFront | API origin | `execute-api` | Sign-in works on |
|---|---|---|---|---|
| `prepare` | No | `execute-api` | Open | AWS address |
| `both` | Yes, with its certificate | `<api>` | Open | AWS address and `<site>` |
| `own` | Yes | `<api>` | Closed | `<site>` only |

**Never skip `both`**, in either direction: the API can change before CloudFront does, which cuts `/api/*`.

The records of `<site>` and `<api>` belong to the repository `nubesegura-aws-dns`: ask for them there, never create
them by hand.

Do the steps in order. Each one leaves a working portal if the work stops there.

1. **Probe certificate** (owner, ACM console, us-east-2): request one temporary public certificate for `<site>` and
   `<api>`, DNS validation, RSA 2048. It only serves to read the two validation CNAMEs.
2. **First DNS request:** the two validation CNAMEs, `_<hex>.<site>` and `_<hex>.<api>`, as the probe shows them. Go on
   only when the probe is **Issued**: without it `apply` waits for the certificates and runs out of time.
3. Deploy with `prepare`. It creates both certificates, the domain of the API and their alarms.
4. **Second DNS request:** `<site>` A and AAAA, kind `cloudfront`, target = output `DistributionDomainName`; `<api>` A,
   kind `apigateway-regional`, region `us-east-2`, target = output `ApiRegionalDomainName`. Until step 5, `<site>` gives
   a TLS error. When `https://<api>/api/catalog` answers 401, delete the probe.
5. Deploy with `both`. Sign in and out on `https://<site>/` and read both views.
6. Change the start URL of the application (M4) and sign in from the tile.
7. Close the tabs still open at the AWS address, then deploy with `own`.

To undo `prepare`: first ask `nubesegura-aws-dns` to remove the three aliases, if published, then revert the pull request
and `apply`. Keep the validation CNAMEs until the certificates are deleted.

Never remove the validation CNAMEs while the certificates exist: the renewal needs them. From step 6 on, put the start
URL back before going to `prepare`. Change `SiteDomainName` only in `prepare`: apply, then plan again for `both`.

The AWS address cannot be removed: after `own` it still loads the page, without data, and its sign-in fails.

## Termination protection

`apply` turns it on for both stacks, on every run. To delete a stack on purpose, turn it off first (CloudFormation
console, stack, "Stack actions", "Edit termination protection", in the Region of the stack). The next `apply` turns it
on again.

## When a deployment fails

The log shows the stack, its state, the logical IDs that failed and the kind of error. The reason is not printed, because
it can contain account IDs: read it in the CloudFormation console, tab Events, in the Region of the stack.

| State or symptom | What to do |
|---|---|
| Update rolled back (`UPDATE_ROLLBACK_COMPLETE`) | Correct the cause and merge, or run `deploy` again; then `apply` |
| `UPDATE_ROLLBACK_FAILED` | CloudFormation console, "Continue update rollback", then as above |
| First creation failed (`ROLLBACK_COMPLETE`) | Delete the stack, correct the cause, run `deploy` again, then `apply` |
| `REVIEW_IN_PROGRESS` | A first change set that was not executed. Nothing to clean: apply it, or run `deploy` again |
| First creation ends in `ROLLBACK_FAILED` on the user pool | The pool has deletion protection. In the Cognito console check that it has no users, turn deletion protection off, then delete the stack. If the pool is still there, delete it too. Run `deploy`, then `apply` |
| Only the edge stack failed | The application stack stays. Correct the cause, run `deploy` again, then `apply`. If it was the first creation of the edge stack, delete that stack before |
| "The distribution changed after the edge stack was planned" | Run `deploy` again, then `apply` |
| Publishing the site or the smoke test failed | Run `deploy` again, then `apply`: the executed change sets are gone |
| "The edge stack gives no certificate of the site" | Set `AddressStage` to `prepare`, merge and apply; then go on from step 4 of "Own address" |
| A certificate stays pending validation | Check the validation CNAMEs. To leave, with the owner's approval: "Cancel update" (`cancel-update-stack`) on a stack being updated; delete a stack being created (first deployment, rebuild). ACM gives up after 72 hours |
| `apply` ran out of time | CloudFormation goes on: wait for the final state of the stack, then run `deploy` and `apply` again |
| "The operation on the ... stack failed" after its update completed | Termination protection was refused: find the denied `cloudformation:UpdateTerminationProtection` in CloudTrail. The site was not published and, if the refusal is on the application stack, the edge change set was not executed. Every `apply` ends in red until the permission is fixed |

A failed first creation removes its data bucket, user pool and audit log groups. They are kept only when a stack that
was created successfully is deleted.

With real data: the roles of the catalog and exceptions functions have no `s3:ListBucket`, so a connected document that
was never published shows in their logs as `AccessDenied`, and the `data-source` alarm goes off and sends an email.
Connect a source only after its first publication; do not add `ListBucket`.

## Rollback

Revert the change with a pull request into `main`, then `apply` the plan of the new `deploy` run. `main` then matches
what runs. An older plan cannot be applied.

One change is not undone by a revert: see "Permission of the exceptions function".

## Permission of the exceptions function

The API invokes the exceptions function, `fnc-useast2-ctrlportal-exceptions-read-org`, through a resource policy
(`AWS::Lambda::ResourcePolicy`) that allows its route and denies every other invocation. Its role and its log group keep
the name `...-exceptions-org`. A function has one policy and both `AWS::Lambda::Permission` and the resource policy write
it: never use both for one function, and do not edit the policy by hand.

A resource policy cannot be added to a function that already has a permission: CloudFormation refuses the plan. The
function is therefore replaced under a new name and receives its policy before the API reaches it (`DependsOn` of the
integration).

### The deployment that replaces the function

Deploy it alone, with sample data. Some reads can fail for a moment while the API takes the new function; three 5xx in
five minutes send the alarm email.

1. **Before the merge:** sign in and read the exceptions list, so that a later failure is known to come from this change.
2. **Before `apply`:** the plan must show these rows. The summary marks two of them, **REPLACED** and **DELETED**.

   | Logical ID | Action | Replacement | `PolicyAction` |
   |---|---|---|---|
   | `ExceptionsFunction` | Modify | `True` | `ReplaceAndDelete` |
   | `ExceptionsResourcePolicy` | Add | | |
   | `ExceptionsIntegration` | Modify | `False` | |
   | `ExceptionsPermission` | Remove | | `Retain` |

   This only reads:

   ```
   aws cloudformation describe-change-set --stack-name stk-useast2-ctrlportal-app-org --change-set-name <plan> \
     --region us-east-2 --profile <profile> \
     --query "Changes[].ResourceChange.[LogicalResourceId,Action,PolicyAction,Replacement]" --output table
   ```

   Do not `apply` with any other addition, removal or replacement. Rows that only follow a new build of the shared code
   are explained to the owner first.
3. **During `apply`:** in the events of the stack, the order is function, policy, integration and then the cleanup, which
   deletes the old function.
4. **As soon as `apply` ends, green or red:** sign in and read the list. The smoke test and an answer of 401 without a
   token prove nothing about this permission. The read leaves its access record in the log group of the exceptions
   function, as before.
5. **The old function no longer exists.** This read must answer `ResourceNotFoundException`:

   ```
   aws lambda get-function --function-name fnc-useast2-ctrlportal-exceptions-org --region us-east-2 \
     --profile <profile> --query Configuration.FunctionName
   ```

   If it still exists, delete it with the owner's approval. A green stack does not replace this check.
6. **The policy of the new function** holds `AllowApiRoute` and `DenyOtherInvocation` and nothing else (this only reads):

   ```
   aws lambda get-policy --function-name fnc-useast2-ctrlportal-exceptions-read-org --region us-east-2 \
     --profile <profile> --query Policy --output text
   ```

7. **Direct invocation** (it invokes functions: it needs the owner's approval at that moment). For
   `fnc-useast2-ctrlportal-exceptions-read-org` and `fnc-useast2-ctrlportal-register-org`, by name and with the
   qualifier `$LATEST`:

   ```
   aws lambda invoke --function-name <function> --region us-east-2 --profile <profile> <output file>
   aws lambda invoke --function-name <function> --qualifier '$LATEST' --region us-east-2 --profile <profile> <output file>
   ```

   Use a profile that is allowed to invoke functions. Expected result: each of the four calls fails with
   `AccessDeniedException`, its message says that a resource-based policy denies it explicitly, and the list still reads
   through the API. Any other denial proves nothing.

The deployment is complete with checks 4 to 7.

### If it stops

| It stops at | Read | How to continue |
|---|---|---|
| Plan refused (`deploy` red) | The list reads; nothing changed | Read the reason in the change set; do not turn validation off |
| `UPDATE_ROLLBACK_COMPLETE` | The list reads, with the old function and its permission | Correct the cause, `deploy`, `apply` |
| `UPDATE_ROLLBACK_FAILED` | The list, and the function that the integration points to | "Continue update rollback", then as above |
| `apply` red after the stack (site or smoke test) | The list reads | Run `deploy` and `apply` again |

### Way back

1. **The list answers 5xx and the function logs no request:** remove only the `Deny` statement, in one pull request with
   the test that asserts it; then `deploy` and `apply`, and read the list. The policy is updated in place. Do not remove
   the resource: that deletes the whole policy of the function.
2. **Any other reason:** in one pull request, revert the change and add `DependsOn: ExceptionsPermission` to
   `ExceptionsIntegration`, so that the permission exists before the API returns to the old name; adjust the tests. Then
   `deploy` and `apply`, and read the list. The plan shows the function replaced, the permission added and the resource
   policy removed.

## Rebuild after the application stack was deleted

Deleting the stack keeps the data bucket with its policy, the user pool, and the log groups
`/aws/apigateway/apig-useast2-ctrlportal-org` and `/aws/lambda/fnc-useast2-ctrlportal-exceptions-org`. Their names are
fixed or their identity matters, so a normal deployment cannot simply run again.

To delete everything first: go to `prepare` (from `own`, through `both`), because the certificate of the edge stack
cannot be deleted while the distribution uses it, and put the start URL back to the AWS address. Then turn off the
termination protection of both stacks, empty the site bucket (all versions), delete the edge stack, then delete the
application stack.

Rebuild with `AddressStage` set to `prepare`.

Then choose one:

**Keep the users and the audit records (import).**

1. Delete the bucket policy of the data bucket (S3 console). The deployment creates it again. Until then the bucket does
   not deny reads of the exceptions or writes of the published data: do all the steps in one session.
2. Make a temporary template from `templates/app.yaml` with only the resources `UserPool`, `DataBucket`, `ApiLogGroup` and
   `ExceptionsLogGroup`, with their properties and deletion policies, and without the sections `Transform`,
   `Parameters`, `Conditions` and `Outputs`. Do not commit it.
3. In CloudFormation, create the stack `stk-useast2-ctrlportal-app-org` "with existing resources (import resources)" with
   that template. Identifiers: the user pool ID, the bucket name and the two log group names.
4. Run `deploy`, then `apply`. They add the rest to the imported stack. If the edge stack still exists, `apply` stops
   after the application stack: run both again.

**Start clean** (loses the user identifiers that the audit records use): turn off the deletion protection of the pool and
delete it, delete the policy of the data bucket, empty and delete the bucket, delete the two log groups, then run `deploy`
and `apply`.

After either one:

- The site has a new AWS address: update the application start URL (M4).
- Ask `nubesegura-aws-dns` to point `<site>` and `<api>` to the new targets (step 4 of "Own address"). Wait for the TTL
  of the old records, then go to `both`: CloudFront can refuse an alias whose record points to another distribution.
- With a new user pool, update the audience too (M4).
- The alert topics are new: confirm both emails again (M6).

## Audit records

CloudWatch Logs Insights, us-east-2.

Reads and refusals of the exceptions, in `/aws/lambda/fnc-useast2-ctrlportal-exceptions-org` (the log group of the
function `...-exceptions-read-org`):

```
fields time, sub, result, reference
| filter event = "access"
| sort @timestamp desc
```

`sub` is the identifier of the user in the user pool: search it in the Cognito console to find the person. `reference`
is the request ID that the page shows with an error.

Requests rejected before a function (no token or a bad one), in `/aws/apigateway/apig-useast2-ctrlportal-org`:

```
fields time, route, status, sourceIp, requestId
| filter status = "401"
| sort @timestamp desc
```

`sourceIp` there is the address of CloudFront. The address of the client is in the CloudFront log, in us-east-1,
`/aws/vendedlogs/cloudfront/ctrlportal-org`. Log groups keep 90 days.
