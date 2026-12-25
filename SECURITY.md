# Security Policy

Omni is a local-first macOS utility with access to sensitive surfaces: microphone, clipboard, screenshots, Accessibility, and Screen Recording. We take security reports seriously.

## Reporting a vulnerability

Please **do not open a public issue** for security problems. Use GitHub's private vulnerability reporting (Security → Report a vulnerability) or contact the maintainers privately. Include:

- a description of the issue and its impact
- steps to reproduce or a proof of concept
- affected version / commit
- any suggested fix

We will acknowledge the report and coordinate disclosure.

## Scope

In scope:
- unintended network transmission of audio, clipboard, screenshots, or transcripts
- privilege escalation or bypass of permission checks
- unsafe model download / update verification
- command injection or path traversal in build/release scripts

Out of scope:
- issues requiring a compromised local account or malware already running as the user
- Gatekeeper warnings caused by unsigned/self-signed development builds (use Developer ID + notarization for trusted releases)
