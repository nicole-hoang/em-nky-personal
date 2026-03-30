# Archetype Classification Table

## Archetypes

| Archetype | Primary signals | Semgrep base preset | Coverage |
|-----------|----------------|---------------------|----------|
| REST API (Node) | express/fastify/nestjs in deps | `p/ci,p/owasp-top-ten,p/nodejs,p/express` | 80% |
| REST API (Python) | fastapi/flask/django in deps | `p/ci,p/owasp-top-ten,p/python,p/bandit` | 80% |
| REST API (Go) | gin/echo/chi + go.mod | `p/ci,p/owasp-top-ten,p/golang` | 80% |
| Frontend SPA | react/vue/svelte, no server deps | `p/ci,p/react,p/xss,p/javascript` | 60% |
| Full-stack | next.js dep | `p/ci,p/react,p/nextjs,p/owasp-top-ten` | 70% |
| CLI/Library | bin field, no server deps | `p/ci,p/security-audit` | 70% |
| IaC/DevOps | Dockerfile/Terraform present | `p/ci,p/dockerfile,p/terraform` | 50% |
| Data/ML | numpy/pandas/torch in deps | `p/ci,p/python,p/bandit` | 65% |

Multi-stack projects get **all** matching archetypes — rulesets are additive.

## Customization Signals (additive on top of base preset)

| Signal | Action |
|--------|--------|
| `tsconfig.json` exists | `+ p/typescript` |
| jwt/passport/jose dep | `+ p/jwt` |
| sequelize/prisma/typeorm/drizzle dep | `+ p/sql-injection` |
| pug/ejs/jinja2/handlebars dep | `+ p/xss` |
| `.env` file exists | force `+ p/secrets` |
| GitHub Actions workflow exists | add sonar PR decoration params |
| `*/migrations/` dir exists | add to `sonar.coverage.exclusions` |
| `*/generated/` dir exists | add to `sonar.cpd.exclusions` + coverage exclusions |
| `docs/code-standards.md` has coverage value | override coverage default |

## SonarQube Profile Selection

```
if SONAR_HOST_URL + SONAR_TOKEN set:
  GET /api/qualityprofiles/search?language=<detected_lang>
  if archetype is API/backend AND "Sonar way Recommended" available:
    → use "Sonar way Recommended"
  else:
    → use "Sonar way"

  coverage path per stack:
    node/ts:  sonar.javascript.lcov.reportPaths=coverage/lcov.info
    python:   sonar.python.coverage.reportPaths=coverage.xml
    go:       sonar.go.coverage.reportPaths=coverage.out
    jvm:      sonar.java.binaries=target/classes

else:
  skip profile selection — config coverage path + exclusions only
```
