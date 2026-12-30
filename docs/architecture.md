# Architecture - Controls Portal

> **Status:** set to real data, with no source connected yet. The own address is being added in [stages](runbook.md#own-address); real data is not loaded.

The controls portal is a read-only website, behind login, that shows the security controls of the organization. Diagrams: [components](architect_components.png) and [layers](architect_layers.png); sources in `architect_components.drawio`, `architect_layers.drawio` and `scripts/diagrams/`.

## How it works

1. The browser loads a static Flutter web site from CloudFront. The site files contain no control data.
2. The user signs in with IAM Identity Center. A Cognito user pool receives the SAML assertion and issues short-lived tokens.
3. The page calls the API on the same address, under `/api/`. CloudFront sends these requests to API Gateway, which checks the token.
4. The function reads the current groups of the user from the Identity Store and decides what the user may see.
5. The function returns the catalog, or the exceptions when the user is an administrator.

The catalog and the exceptions have separate routes, functions, roles and storage paths. The owners of the data publish it through a function: the publisher says what it sends, catalog or exceptions, and each document is validated before it replaces the previous one.

With sample data, the functions read fake documents packaged as layers, and the publication does not exist.

### Own address

The parameter `AddressStage` sets the address of the portal. In `prepare`, the site answers on the CloudFront address and CloudFront reaches the API at its `execute-api` address; the certificates and the domain of the API are created. In `both`, the site also answers on its own name and CloudFront reaches the API at `api.` of that name. In `own`, sign-in is accepted only on the own name and the `execute-api` address is closed. The DNS records are owned by `nubesegura-aws-dns`.

## Decisions

Records with their context are in [adr](adr/).

| # | Decision | Reason | Alternatives rejected |
|---|---|---|---|
| D1 | Cognito with SAML proves the identity; the API reads the groups live from the Identity Store | A group removed in Identity Center stops giving access in minutes, not when a token or a login cookie expires | Groups inside the token; an OAuth customer managed application, which is not meant for website login |
| D2 | One distribution for the site and the API | Same origin: no CORS and one address | A separate API address for the browser |
| D3 | HTTP API with a JWT authorizer and stage throttling | Two `GET` routes need nothing more | REST API |
| D4 | One function and one role per route | An error in the catalog cannot expose the exceptions | One function with both routes |
| D5 | Publishers invoke a validation function and declare what they send; they never write to the bucket | A bad publication never replaces the last valid one, and exceptions cannot be stored as a catalog | Direct upload to the bucket with validation afterwards |
| D6 | A role that can only publish, for the repository that needs it | Least privilege | The deploy role |
| D7 | Hook exceptions are read live, without cache | A change appears the next time the view is loaded | A periodic copy |
| D8 | One parameter chooses sample or real data for every source | Both kinds of data can never appear together | One switch per source |
| D9 | Two stacks: the application in us-east-2, and in us-east-1 only what CloudFront requires there | AWS limitation for the certificate, the log delivery and the metrics of CloudFront | Everything in us-east-1 |
| D10 | One environment, no VPC, no resource that charges by the hour | Few users and a read-only service | - |

## Resource inventory

Names: `<acronym>-<region>-ctrlportal[-<descriptor>]-org`. `<account-id>` is resolved at deployment. Every resource that accepts tags has `team-owner`, `project-name`, `app-name`, `repo-name` and `env-type`.

There is one environment, `org`.

**When:** S1 = first deployment, S4 = only with real data, AD = added for the own address.

### Stack `stk-useast2-ctrlportal-app-org` (us-east-2)

| Resource | Type | Name | Key settings | When |
|---|---|---|---|---|
| Site bucket | `AWS::S3::Bucket` | `bckt-useast2-ctrlportal-site-<account-id>-org` | Private, SSE-S3, versioning, lifecycle, TLS required | S1 |
| Origin access control | `AWS::CloudFront::OriginAccessControl` | `oac-useast2-ctrlportal-site-org` | Always signs, SigV4 | S1 |
| Distribution | `AWS::CloudFront::Distribution` | `cfd-useast2-ctrlportal-org` (tag `Name`) | HTTPS, `PriceClass_100`, country block, `/api/*` without cache; own name and certificate outside `prepare` | S1 |
| Response headers policy | `AWS::CloudFront::ResponseHeadersPolicy` | `rhp-useast2-ctrlportal-org` | CSP, HSTS, no framing | S1 |
| User pool | `AWS::Cognito::UserPool` | `cgnp-useast2-ctrlportal-org` | Lite, case-sensitive, no registration, deletion protection, retained | S1 |
| SAML provider | `AWS::Cognito::UserPoolIdentityProvider` | `IdentityCenter` | Metadata address from a `NoEcho` parameter, no mapped attributes | S1 |
| App client | `AWS::Cognito::UserPoolClient` | `cgnc-useast2-ctrlportal-org` | Public, code with PKCE, scope `openid`, one provider, no password flow, short tokens | S1 |
| Login domain | `AWS::Cognito::UserPoolDomain` | Prefix, set as a parameter | Hosted login | S1 |
| API | `AWS::ApiGatewayV2::Api` | `apig-useast2-ctrlportal-org` | HTTP API | S1 |
| Routes and integrations | `AWS::ApiGatewayV2::Route`, `Integration`, `AWS::Lambda::Permission`, `ResourcePolicy` | `GET /api/catalog`, `GET /api/exceptions` | One function each, authorizer on both | S1 |
| Authorizer | `AWS::ApiGatewayV2::Authorizer` | `apiga-useast2-ctrlportal-org` | JWT, issuer and audience of the user pool | S1 |
| API stage | `AWS::ApiGatewayV2::Stage` | `$default` | 5 requests per second, burst 20; JSON access log | S1 |
| Catalog function | `AWS::Serverless::Function` | `fnc-useast2-ctrlportal-catalog-org` | Python 3.14, arm64, 512 MB, 15 s | S1 |
| Exceptions function | `AWS::Serverless::Function` | `fnc-useast2-ctrlportal-exceptions-read-org` | Python 3.14, arm64, 512 MB, 15 s. Its role and log group are named `...-exceptions-org` | S1 |
| Catalog sample layer | `AWS::Serverless::LayerVersion` | `lyr-useast2-ctrlportal-samples-catalog-org` | Fake catalog documents, only with sample data | S1 |
| Exceptions sample layer | `AWS::Serverless::LayerVersion` | `lyr-useast2-ctrlportal-samples-exceptions-org` | Fake exceptions documents, only with sample data | S1 |
| Publication function | `AWS::Serverless::Function` | `fnc-useast2-ctrlportal-publish-org` | Python 3.14, arm64, 256 MB, 10 s | S4 |
| Function roles | `AWS::IAM::Role` | `iamr-useast2-ctrlportal-{catalog,exceptions,publish}-org` | One per function, permissions boundary | S1, S4 |
| Publisher role | `AWS::IAM::Role` | `iamr-useast2-ctrlportal-publisher-org` | OIDC, only invokes the publication function | S4 |
| Data bucket | `AWS::S3::Bucket` | `bckt-useast2-ctrlportal-data-<account-id>-org` | Private, SSE-KMS, versions for 30 days, TLS required, writes only by the publication role and named administrators, retained; empty until S4 | S1 |
| Policies | `AWS::S3::BucketPolicy`, `AWS::SNS::TopicPolicy` | - | One per bucket and topic | S1 |
| Log groups | `AWS::Logs::LogGroup` | `/aws/lambda/fnc-useast2-ctrlportal-*-org`, `/aws/apigateway/apig-useast2-ctrlportal-org` | 90 days | S1, S4 |
| Alert topic | `AWS::SNS::Topic`, `Subscription` | `sns-useast2-ctrlportal-alerts-org` | Email from a `NoEcho` parameter, TLS required | S1 |
| Alarm, API failures | `AWS::CloudWatch::Alarm` | `alrm-useast2-ctrlportal-api-5xx-org` | 3 or more 5xx in 5 minutes | S1 |
| Alarm, requests | `AWS::CloudWatch::Alarm` | `alrm-useast2-ctrlportal-api-requests-org` | More than 2,000 in one hour | S1 |
| Alarm, data source | `AWS::CloudWatch::Alarm`, `AWS::Logs::MetricFilter` | `alrm-useast2-ctrlportal-data-source-org` | A source of data does not answer | S1 |
| Budget | `AWS::Budgets::Budget` | `bdg-useast2-ctrlportal-org` | 10 USD a month, notices at 80 % and 100 % | S1 |
| API certificate | `AWS::CertificateManager::Certificate` | `acm-useast2-ctrlportal-api-org` (tag `Name`) | DNS validation | AD |
| Alarms, API certificate | `AWS::CloudWatch::Alarm` | `alrm-useast2-ctrlportal-api-cert-{30,7}-org` | Expiry in 30 and 7 days | AD |
| API domain | `AWS::ApiGatewayV2::DomainName` | `api.<site domain>` | Regional, TLS 1.2 | AD |
| API mapping | `AWS::ApiGatewayV2::ApiMapping` | - | Maps the domain to the stage, no path prefix | AD |

### Stack `stk-useast1-ctrlportal-edge-org` (us-east-1)

| Resource | Type | Name | Key settings | When |
|---|---|---|---|---|
| CloudFront log group | `AWS::Logs::LogGroup` | `/aws/vendedlogs/cloudfront/ctrlportal-org` | 90 days | S1 |
| Log delivery | `AWS::Logs::DeliverySource`, `DeliveryDestination`, `Delivery` | `ctrlportal-cloudfront-org` | Access log of the distribution; no house acronym exists for these types | S1 |
| Site certificate | `AWS::CertificateManager::Certificate` | `acm-useast1-ctrlportal-site-org` (tag `Name`) | DNS validation | AD |
| Alarms, site certificate | `AWS::CloudWatch::Alarm` | `alrm-useast1-ctrlportal-site-cert-{30,7}-org` | Expiry in 30 and 7 days | AD |
| Alarm, downloads | `AWS::CloudWatch::Alarm` | `alrm-useast1-ctrlportal-downloads-org` | More than the threshold parameter in 24 hours | S1 |
| Alert topic and policy | `AWS::SNS::Topic`, `TopicPolicy`, `Subscription` | `sns-useast1-ctrlportal-alerts-org` | Email from a `NoEcho` parameter, TLS required | S1 |

### Used, not created here

| Resource | Owner |
|---|---|
| Deploy role, OIDC provider, permissions boundary, artifacts bucket | Accounts baseline |
| Identity Center instance, users and groups | Identity Center repository |
| SAML application of the portal | Manual step: AWS only allows its creation in the console |
| Hook exceptions table | `nubesegura-aws-cfn-hooks` |
| DNS records | `nubesegura-aws-dns` |

## Data

| Data | Class | Where | Kept |
|---|---|---|---|
| Control catalog | Internal | Data bucket, `catalog/` | Current version; old ones 30 days |
| Copy of the Checkov exceptions | Confidential | Data bucket, `exceptions/` | Current version; old ones 30 days |
| Hook exceptions | Confidential | Table of the hooks repository | Decided by its owner |
| Logs, with an opaque user identifier and client IP addresses (API and CloudFront access logs) | Personal data | CloudWatch Logs | 90 days |

This repository contains only fake samples. Real data goes directly from its owner to AWS.
