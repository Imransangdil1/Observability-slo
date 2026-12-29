# Checkout SLO as code

Creates a folder, a dashboard and two burn-rate alerts in Grafana, and pages through PagerDuty.
Also holds a k6 load test and GitHub Actions checks. The target is 99% of requests succeeding.

## Before you start
- Run this on the machine where `curl http://localhost:30080/grafana/api/health` answers (`cplane-01` in the lab).
- If you loaded `checkout-slo.yaml` earlier, remove it first so you don't get duplicate alerts:

      kubectl delete -n otel-demo -f checkout-slo.yaml
      kubectl rollout restart -n otel-demo deployment/grafana

  The restart also clears anything you made by hand in Grafana, so export that first.

## Use it
    read -rsp 'Grafana user:password: ' TF_VAR_grafana_auth && export TF_VAR_grafana_auth
    terraform init
    terraform plan
    terraform apply

The demo chart's default login is user `admin`, password `admin`. It is a lab default: never use it anywhere real.

Run `terraform apply` again whenever Grafana loses its settings.
Run `terraform destroy` to remove everything this project created.

## Page through PagerDuty
1. In PagerDuty, open a service, add the **Events API v2** integration and copy its integration key.
2. Run this line by itself, paste the key and press Enter:

       read -rsp 'PagerDuty key: ' TF_VAR_pagerduty_integration_key && export TF_VAR_pagerduty_integration_key

3. Run `terraform apply`. The output should say `paging = "PagerDuty"`.

Set the key in every new terminal. Applying without it switches paging off.
The fast alert arrives as critical and the slow one as warning.

## Load test with k6
    k6 run k6/checkout.js
    k6 run -e RATE=5 -e DURATION=10m k6/checkout.js

| Setting | Default | Meaning |
|---|---|---|
| `BASE_URL` | `http://localhost:30080` | Shop address |
| `RATE` | 2 | Checkouts per second |
| `DURATION` | `2m` | How long to run |
| `SLO_TARGET` | 0.99 | Share of checkouts that must succeed |
| `P95_MS` | 1000 | 95% of checkouts must be faster than this |

k6 exits with 0 on a pass and 99 when a limit is broken, which is what stops a pipeline.

## GitHub Actions
| Workflow | When | What it does |
|---|---|---|
| `check.yml` | Every pull request, and pushes to `main` | Creates and removes everything in a throwaway Grafana, and checks that the load test compiles |
| `load-test.yml` | By hand | Runs k6 against an address GitHub can reach |

Neither needs a secret. Do not make the lab public so that GitHub can reach it: port 30080 also
serves Grafana with admin rights and no login. Run k6 on `cplane-01` instead.

## Change it
| Goal | Command |
|---|---|
| Stricter target | `terraform apply -var slo_target=0.995` |
| Another service | `terraform apply -var service=frontend` (replaces checkout) |

## Files
| File | Purpose |
|---|---|
| `versions.tf` | Terraform and provider versions, Grafana connection |
| `variables.tf` | Settings you can change |
| `main.tf` | Queries, folder, dashboard and alerts |
| `dashboard.json.tftpl` | Dashboard layout |
| `pagerduty.tf` | Contact point, created only when a key is set |
| `outputs.tf` | Values printed after apply |
| `k6/checkout.js` | Load test |
| `.github/workflows/` | Pull request checks and the manual load test |

`terraform.tfstate` is Terraform's record of what it created. Keep it private and never commit it: it
contains the PagerDuty key in plain text. `.gitignore` already excludes it.

The provider warns that contact points use an API planned for removal in Grafana 14. It works on the lab's 13.4.
