<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Container App Environment

Azure Container Apps managed environments as a map, with logs, VNet integration and workload
profiles. Apps deploy into them with `libre-devops/container-app/azurerm`.

[![CI](https://github.com/libre-devops/terraform-azurerm-container-app-environment/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-container-app-environment/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-container-app-environment?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-container-app-environment/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-container-app-environment)](./LICENSE)

---

## Overview

```hcl
module "container_app_environment" {
  source  = "libre-devops/container-app-environment/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-dev-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  container_app_environments = {
    "cae-ldo-uks-dev-001" = {}
  }
}
```

That single entry gets a Consumption-only managed environment. Every knob is an explicit
override, and the outputs (`container_app_environment_ids_zipmap`, `default_domains`) are shaped
to feed straight into a container app module.

- **Environments as a map.** Provision many environments in one call via `for_each`.
- **Logs where you want them.** Pass `log_analytics_workspace_id` to ship container app console
  and system logs to your workspace; without it the environment has no log destination (streaming
  only).
- **Private when you need it.** `infrastructure_subnet_id` places the environment in your VNet
  (the subnet needs a /23 or larger with the `Microsoft.App` delegation), and
  `internal_load_balancer_enabled` then makes it fully private, a combination a validation
  enforces so you cannot ask for a private environment with no subnet.
- **Workload profiles.** The default is Consumption-only; add `workload_profiles` for dedicated
  or GPU compute. Zone redundancy is there when you want it.
- **A system identity by default.** Every environment gets a system-assigned managed identity (for
  pulling images or dapr telemetry) unless `identity` is set: `{ type = "None" }` for none, or
  `UserAssigned` and `"SystemAssigned, UserAssigned"` with `identity_ids`.
  `identity_principal_ids` maps each environment to its system-assigned principal id.

## Upgrading from 5.0.x to 5.1.0

**System-assigned identity.** Every environment now gets a system-assigned managed identity unless
`identity` is set. An existing environment that had no identity gets an in-place update that adds
one on the next apply; the environment is not replaced. To keep an environment without one, set
`identity = { type = "None" }` on it:

```hcl
container_app_environments = {
  "cae-ldo-uks-prd-001" = {
    identity = { type = "None" }
  }
}
```

An environment that already sets `identity` plans as it did on 5.0.x. 5.1.0 also checks at plan
time what the provider or Azure refused at apply: `identity.type` must be `None`, `SystemAssigned`,
`UserAssigned` or `"SystemAssigned, UserAssigned"`, and `identity_ids` is required for a
`UserAssigned` type and not allowed for the others.

## Upgrading from 4.x

This release needs azurerm `>= 5.0.0, < 6.0.0`. azurerm 5 registers no resource providers by
default, so the calling stack's provider block should list what it needs, for example
`resource_providers_to_register = ["Microsoft.App"]`, plus `Microsoft.OperationalInsights` when you
pass a workspace.

No input changes. azurerm 5 stopped inferring the environment's `logs_destination` from
`log_analytics_workspace_id` and now rejects a workspace without it, so the module sets
`logs_destination = "log-analytics"` whenever a workspace is given and leaves it empty otherwise,
which is what azurerm 4 did. An existing environment plans the same.

## Examples

- [`examples/minimal`](./examples/minimal) - one Consumption-only environment, applied and
  verified in CI.
- [`examples/complete`](./examples/complete) - an environment wired to a Log Analytics workspace
  with a workload profile and a system-assigned identity.
