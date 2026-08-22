variable "name" {
  type        = string
  description = <<-EOT
    The authorization's name. Required and force-new.

    NOTE THE PROVIDER'S DOCUMENTATION DESCRIBES THIS ARGUMENT AS "the name of the ExpressRoute circuit", WHICH IS WRONG -- it is
    the name of the authorization, and the circuit is named separately in `express_route_circuit_name`. The same copy-paste error
    appears on `resource_group_name`. This module follows the schema and the resource's actual behaviour, not that text.

    NAME IT FOR WHO OR WHAT REDEEMS IT. An authorization is valid for exactly one connection, so a circuit accumulates one per
    consuming virtual network -- and the only way to tell later which key went to whom is this name. `auth-payments-vnet` beats
    `auth1`.
  EOT

  validation {
    condition     = length(trimspace(var.name)) > 0
    error_message = "name must not be empty."
  }

  validation {
    condition     = !startswith(trimspace(var.name), "/subscriptions/")
    error_message = "name looks like a Resource ID, but this argument takes the authorization's NAME. Note the provider's own documentation mislabels this argument as the circuit's name; the circuit is `express_route_circuit_name`."
  }
}

variable "resource_group_name" {
  type        = string
  description = <<-EOT
    The resource group holding the ExpressRoute circuit. Required and force-new.

    This module does not create the resource group. Note the provider's documentation mislabels this argument too, describing it
    as the group "in which to create the ExpressRoute circuit"; the circuit already exists and this is where it lives.
  EOT

  validation {
    condition     = length(trimspace(var.resource_group_name)) > 0
    error_message = "resource_group_name must not be empty."
  }

  validation {
    condition     = !startswith(trimspace(var.resource_group_name), "/subscriptions/")
    error_message = "resource_group_name looks like a Resource ID, but this argument takes the resource group's NAME."
  }
}

variable "express_route_circuit_name" {
  type        = string
  description = <<-EOT
    The name of the ExpressRoute circuit this authorization is issued on. Required and force-new.

    THE NATURAL SOURCE IS `terraform-azurerm-express-route-circuit`'s `name` output. Note this resource takes the circuit's NAME
    plus a resource group rather than its ID, so two arguments must agree and nothing here can confirm they do.

    ISSUING AN AUTHORIZATION IS AN ACT OF DELEGATION, not a configuration change to the circuit. It creates a key that lets
    someone in **another subscription** attach a virtual network gateway to this circuit -- consuming bandwidth the circuit's
    owner pays for. Microsoft's terms for the two sides are "circuit owner" and "circuit user".

    A CIRCUIT ACCEPTS AT MOST TEN AUTHORIZATIONS, and each is good for exactly one connection.
  EOT

  validation {
    condition     = length(trimspace(var.express_route_circuit_name)) > 0
    error_message = "express_route_circuit_name must not be empty."
  }

  validation {
    condition     = !startswith(trimspace(var.express_route_circuit_name), "/subscriptions/")
    error_message = "express_route_circuit_name looks like a Resource ID, but this argument takes the circuit's NAME. Pass `terraform-azurerm-express-route-circuit`'s `name` output, not its `id`."
  }

  # An ExpressRoute Direct PORT is the plausible wrong parent: the sibling
  # azurerm_express_route_port_authorization is structurally identical and takes one.
  validation {
    condition     = !can(regex("(?i)^.*expressrouteports?/", trimspace(var.express_route_circuit_name)))
    error_message = "express_route_circuit_name looks like it names an ExpressRoute PORT rather than a circuit. A port authorization is a different resource with an identical shape -- use azurerm_express_route_port_authorization, wrapped by terraform-azurerm-express-route-port-authorization, and note it authorises creating a CIRCUIT rather than connecting a virtual network."
  }
}

variable "timeouts" {
  type = object({
    create = optional(string)
    read   = optional(string)
    delete = optional(string)
  })
  default     = null
  description = <<-EOT
    Operation timeouts. NOTE THERE ARE ONLY THREE -- create, read and delete. **This resource has no `update` timeout**, because
    it has no update: all three of its arguments are force-new.

    SO A FOUR-KEY OBJECT IS THE ONE INPUT THIS MODULE ACCEPTS SILENTLY AND WRONGLY. Object-type conversion discards attributes
    the type does not declare, without an error, so passing `update = "30m"` here produces no message and no timeout -- it simply
    vanishes. That is the only place in this module where a wrong input gives no signal at all.

    THE PROVIDER'S DEFAULTS ARE AMPLE. Creating an authorization generates a key and reserves nothing.
  EOT
}

# NOTE there is deliberately no `tags` variable: azurerm_express_route_circuit_authorization
# exposes no tags attribute. Tag the parent circuit instead.
