# Tests for the module. azurerm is mocked (no credentials, no cloud):
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"
  tags              = { Environment = "tst" }
}

# One environment, nothing but a name: a Consumption-only managed environment.
run "fast_to_get_going" {
  command = apply

  variables {
    container_app_environments = {
      "cae-ldo-uks-tst-001" = {}
    }
  }

  assert {
    condition     = azurerm_container_app_environment.this["cae-ldo-uks-tst-001"].name == "cae-ldo-uks-tst-001"
    error_message = "The environment should be created."
  }

  assert {
    condition     = length(azurerm_container_app_environment.this["cae-ldo-uks-tst-001"].workload_profile) == 0
    error_message = "No workload profiles by default (Consumption-only)."
  }

  assert {
    condition     = azurerm_container_app_environment.this["cae-ldo-uks-tst-001"].logs_destination == null
    error_message = "Without a workspace there should be no log destination, as in azurerm 4."
  }
}

# azurerm 5 no longer infers logs_destination from the workspace and rejects a workspace without it,
# so the module must set log-analytics itself whenever a workspace is given.
run "workspace_sets_log_analytics_destination" {
  command = plan

  variables {
    container_app_environments = {
      "cae-ldo-uks-tst-004" = {
        log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.OperationalInsights/workspaces/log-mock"
      }
    }
  }

  assert {
    condition     = azurerm_container_app_environment.this["cae-ldo-uks-tst-004"].logs_destination == "log-analytics"
    error_message = "A workspace should set logs_destination to log-analytics."
  }

  assert {
    condition     = azurerm_container_app_environment.this["cae-ldo-uks-tst-004"].log_analytics_workspace_id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.OperationalInsights/workspaces/log-mock"
    error_message = "The workspace id should reach the environment."
  }
}

# A VNet-integrated environment with a workspace, a workload profile, and zone redundancy.
run "vnet_integrated_with_profile" {
  command = apply

  variables {
    container_app_environments = {
      "cae-ldo-uks-tst-002" = {
        log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.OperationalInsights/workspaces/log-mock"
        infrastructure_subnet_id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-cae"
        zone_redundancy_enabled    = true
        workload_profiles = [
          { name = "Consumption", workload_profile_type = "Consumption" },
          { name = "dedicated-d4", workload_profile_type = "D4", minimum_count = 1, maximum_count = 3 },
        ]
      }
    }
  }

  assert {
    condition     = length(azurerm_container_app_environment.this["cae-ldo-uks-tst-002"].workload_profile) == 2
    error_message = "Both workload profiles should be configured."
  }

  assert {
    condition     = azurerm_container_app_environment.this["cae-ldo-uks-tst-002"].zone_redundancy_enabled == true
    error_message = "Zone redundancy should be enabled."
  }
}

# A private environment needs a subnet.
run "rejects_internal_lb_without_subnet" {
  command = plan

  variables {
    container_app_environments = {
      "cae-ldo-uks-tst-003" = {
        internal_load_balancer_enabled = true
      }
    }
  }

  expect_failures = [var.container_app_environments]
}

run "identity_unset_gives_system_assigned" {
  command = plan

  variables {
    container_app_environments = {
      "cae-ldo-uks-tst-005" = {}
    }
  }

  assert {
    condition     = azurerm_container_app_environment.this["cae-ldo-uks-tst-005"].identity[0].type == "SystemAssigned"
    error_message = "An unset identity should give the environment a SystemAssigned identity."
  }
}

run "identity_none_gives_no_identity_block" {
  command = plan

  variables {
    container_app_environments = {
      "cae-ldo-uks-tst-005" = { identity = { type = "None" } }
    }
  }

  assert {
    condition     = length(azurerm_container_app_environment.this["cae-ldo-uks-tst-005"].identity) == 0
    error_message = "identity = { type = \"None\" } should leave the environment with no identity block."
  }
}

run "user_assigned_identity_passes_through" {
  command = plan

  variables {
    container_app_environments = {
      "cae-ldo-uks-tst-005" = {
        identity = {
          type         = "UserAssigned"
          identity_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-ldo-uks-tst-001"]
        }
      }
    }
  }

  assert {
    condition     = azurerm_container_app_environment.this["cae-ldo-uks-tst-005"].identity[0].type == "UserAssigned" && length(azurerm_container_app_environment.this["cae-ldo-uks-tst-005"].identity[0].identity_ids) == 1
    error_message = "A UserAssigned identity and its identity_ids should pass through."
  }
}

run "rejects_user_assigned_without_identity_ids" {
  command = plan

  variables {
    container_app_environments = {
      "cae-ldo-uks-tst-005" = { identity = { type = "UserAssigned" } }
    }
  }

  expect_failures = [var.container_app_environments]
}
