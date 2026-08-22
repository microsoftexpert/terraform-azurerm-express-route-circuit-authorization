resource "azurerm_express_route_circuit_authorization" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name

  # The parent is identified by name plus resource group rather than by ID. All three
  # arguments are force-new, so this resource has no in-place edit at all.
  express_route_circuit_name = var.express_route_circuit_name

  dynamic "timeouts" {
    for_each = var.timeouts == null ? [] : [var.timeouts]
    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}

locals {
  # The use status is a computed string -- "Available" until a circuit user redeems the key,
  # "InUse" afterwards. Compared case-insensitively because the provider passes ARM's value
  # through unchanged and this module does not control its casing.
  use_status_normalised = lower(trimspace(azurerm_express_route_circuit_authorization.this.authorization_use_status))

  is_redeemed = local.use_status_normalised == "inuse"

  # nonsensitive() is required here: authorization_key is a sensitive attribute, and a bare
  # comparison against it yields a SENSITIVE bool that Terraform refuses to emit as an output.
  # Unwrapping the presence check is safe -- it reveals whether a key exists, never the key.
  has_authorization_key = nonsensitive(
    azurerm_express_route_circuit_authorization.this.authorization_key != null &&
    azurerm_express_route_circuit_authorization.this.authorization_key != ""
  )
}
