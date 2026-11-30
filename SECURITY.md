# Security Policy

## Reporting a Vulnerability

Please report suspected security vulnerabilities privately through
[GitHub's private vulnerability reporting](https://github.com/mohammed28ali/chucker_flutter_plus/security/advisories/new).
Do not report security vulnerabilities in public issues.

Include the affected version, steps to reproduce the issue, its potential
impact, and any suggested fix. Avoid including real credentials, personal
information, or production traffic in the report. You should receive a response
as soon as the maintainers can investigate.

## Using Chucker Safely

Chucker is a development and debugging tool that can capture request and
response data for local inspection. Treat captured traffic and exported logs as
sensitive data:

- Keep capture and console logging disabled in release builds unless you have
  reviewed and accepted the data exposure risks.
- Configure redaction for credentials and any application-specific sensitive
  headers, body keys, and URL query parameters.
- Avoid sharing exported logs that may contain personal or confidential data.
- Limit local history with `maximumEntries` and `retention` where appropriate.

Redaction helps protect recognized values, but it cannot identify every secret
in arbitrary or unstructured content. Review your app's traffic and logging
configuration before enabling capture in production.
