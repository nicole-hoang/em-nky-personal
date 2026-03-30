# Semgrep Rulesets Catalog

Reference for quality-gates wizard when composing semgrep config.

## Always-On Base

- `p/ci` — CI-optimized rules (low false-positive)
- `p/owasp-top-ten` — OWASP top 10 coverage
- `p/secrets` — hardcoded credential detection

## Archetype → Base Preset

| Archetype | Rulesets |
|-----------|---------|
| REST API (Node) | `p/ci, p/owasp-top-ten, p/nodejs, p/express` |
| REST API (Python) | `p/ci, p/owasp-top-ten, p/python, p/bandit` |
| REST API (Go) | `p/ci, p/owasp-top-ten, p/golang` |
| Frontend SPA | `p/ci, p/react, p/xss, p/javascript` |
| Full-stack (Next.js) | `p/ci, p/react, p/nextjs, p/owasp-top-ten` |
| CLI/Library | `p/ci, p/security-audit` |
| IaC/DevOps | `p/ci, p/dockerfile, p/terraform` |
| Data/ML | `p/ci, p/python, p/bandit` |

## Docs-Signal → Additive Rulesets

| Signal | Add rulesets |
|--------|-------------|
| Express/Fastify | `p/express` |
| NestJS | `p/nodejs` |
| Django | `p/django` |
| FastAPI | `p/python, p/bandit` |
| Spring | `p/spring` |
| React | `p/react` |
| Next.js | `p/nextjs, p/react` |
| TypeScript (tsconfig.json) | `p/typescript` |
| JWT/passport/jose | `p/jwt` |
| ORM (prisma/sequelize/drizzle) | `p/sql-injection` |
| Template engine (ejs/pug/jinja2) | `p/xss` |
| Kubernetes/Helm | `p/kubernetes` |
| GitHub Actions | `p/github-actions` |
| Terraform | `p/terraform` |
| Dockerfile | `p/dockerfile` |
| Payment (stripe/braintree) | `p/secrets` |
| `.env` exists | `p/secrets` |
| GraphQL | `p/owasp-top-ten` |

```
