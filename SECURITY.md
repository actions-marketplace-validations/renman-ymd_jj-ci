# Security

## Reporting a vulnerability

Report it privately, through
[Report a vulnerability](https://github.com/renman-ymd/jj-vet/security/advisories/new)
on this repository's Security tab. It opens a draft security advisory that only
the maintainer can read. Do not open a public issue, pull request or discussion
about it.

Say which part is affected (the command line, the git hooks, the jj aliases, or
the GitHub Action), the jj-vet, jj and Nushell versions, how to reproduce it,
and what an attacker gains.

## What counts

jj-vet runs the commands a repository's `jj-vet.toml` declares. Running it in a
checkout runs that checkout's commands, as running its build would, so a
`jj-vet.toml` that does harm is not a vulnerability in jj-vet. jj-vet itself
running a command the policy did not declare, or changing the working copy or
the repository's history, is.

## What happens next

The conversation stays in the draft advisory. A confirmed vulnerability is
fixed in a new release, and the advisory is published with it, crediting the
reporter unless they ask otherwise.

## Supported versions

Only the latest release, which the moving `v2` tag follows, gets fixes. Earlier
releases are not patched.
