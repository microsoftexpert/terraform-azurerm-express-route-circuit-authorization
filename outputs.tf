output "id" {
  value       = azurerm_express_route_circuit_authorization.this.id
  description = <<-EOT
    The authorization's Resource ID.

    THE CIRCUIT USER NEEDS THIS AS WELL AS THE KEY. Redeeming an authorization takes both the key and the peer circuit's URI, so
    the pair travel together -- and unlike the key, this ID is not a secret.
  EOT
}

output "name" {
  value       = azurerm_express_route_circuit_authorization.this.name
  description = "The authorization's name. Force-new, and the only record of who a key was issued to."
}

output "resource_group_name" {
  value       = azurerm_express_route_circuit_authorization.this.resource_group_name
  description = "The resource group holding the circuit. Force-new."
}

output "express_route_circuit_name" {
  value       = azurerm_express_route_circuit_authorization.this.express_route_circuit_name
  description = "The circuit this authorization is issued on. Force-new."
}

output "authorization_key" {
  value       = azurerm_express_route_circuit_authorization.this.authorization_key
  sensitive   = true
  description = <<-EOT
    The authorization key -- a GUID that lets a circuit user in another subscription attach a virtual network gateway to this
    circuit. **Marked `sensitive` because it is a bearer credential**: whoever holds it can redeem it, and nothing else is
    required.

    `sensitive = true` REDACTS PLAN AND CLI OUTPUT. IT DOES NOT ENCRYPT STATE. The key is written to the state file in plaintext,
    so the control that actually matters is an encrypted, access-controlled remote backend -- never a local state file in a
    repository. Treating the `sensitive` marking as protection is worse than not marking it, because it invites relaxing the
    control that does the work.

    PREFER NOT TO ROUTE IT THROUGH TERRAFORM OUTPUTS AT ALL. Read it once with
    `az network express-route auth list --circuit-name <c> -g <rg>` and hand it over out of band; every consuming configuration
    that reads this output copies the key into its own state as well. `has_authorization_key` below exists so a composition can
    confirm a key was issued without moving it.

    AND IT CANNOT BE ROTATED IN PLACE. Every argument on this resource is force-new, so replacing a leaked key means destroying
    the authorization -- which deletes the peer's connection -- and issuing a new one.
  EOT
}

output "has_authorization_key" {
  value       = local.has_authorization_key
  description = <<-EOT
    Derived, and deliberately not sensitive: `true` when a key has been issued. Presence only -- it never reveals the key.

    THIS IS THE OUTPUT A COMPOSITION SHOULD CONSUME. It lets a caller assert that an authorization exists and was issued a key
    without copying the credential into another state file, which is what reading `authorization_key` would do.

    NOTE `nonsensitive()` IS REQUIRED TO PRODUCE IT. Comparing a sensitive attribute yields a sensitive boolean, and Terraform
    refuses to emit one as an output -- so the presence check is unwrapped explicitly. Unwrapping is safe here precisely because
    the result is one bit about existence rather than anything derived from the value.
  EOT
}

output "authorization_use_status" {
  value       = azurerm_express_route_circuit_authorization.this.authorization_use_status
  description = <<-EOT
    Whether the key has been redeemed -- ARM reports `Available` before a circuit user redeems it and `InUse` afterwards.

    NOT SENSITIVE, AND USEFUL FOR EXACTLY ONE THING: telling an unused authorization from a live one. An `Available` key that has
    been outstanding for months is either a delegation nobody took up or a credential sitting in someone's inbox; both are worth
    closing.
  EOT
}

output "is_redeemed" {
  value       = local.is_redeemed
  description = <<-EOT
    Derived from `authorization_use_status`: `true` once a circuit user has redeemed the key and a connection exists.

    **A `true` HERE RAISES THE COST OF DESTROYING THIS RESOURCE**, because the connection it now backs lives in someone else's
    subscription -- see `destroying_this_deletes_the_peer_connection_in_another_subscription`. A `false` means the authorization
    is still just an outstanding invitation.

    COMPARED CASE-INSENSITIVELY, because the value is ARM's string passed through unchanged and this module does not control its
    casing.
  EOT
}

output "destroying_this_deletes_the_peer_connection_in_another_subscription" {
  value       = true
  description = <<-EOT
    Always `true`, and it is the most consequential thing this module emits.

    MICROSOFT IS EXPLICIT: "Revoking an authorization results in all link connections being deleted from the subscription whose
    access was revoked." So `terraform destroy` on this resource does not merely remove a key -- it tears down a live network
    connection belonging to **someone else's subscription**, which this configuration cannot see, does not manage, and will not
    show in its plan.

    THE PLAN WILL LOOK TRIVIAL. One small authorization record being destroyed reads like removing an unused credential; what
    actually happens is that a peer virtual network loses its route to the on-premises network. There is no output, no diff and no
    warning anywhere in Terraform that says so.

    SO TREAT A DESTROY HERE AS A CHANGE TO ANOTHER TEAM'S NETWORK. Check `is_redeemed` first, and note that `lifecycle` is not
    valid inside a `module` block -- so a caller cannot add `prevent_destroy` and a `CanNotDelete` management lock on the circuit
    is the guard that works.
  EOT
}

output "an_authorization_is_valid_for_exactly_one_connection" {
  value       = true
  description = <<-EOT
    Always `true`. Microsoft: an authorization "is valid for only one connection", and each consuming virtual network needs its
    own.

    SO THE COUNT OF AUTHORIZATIONS IS THE COUNT OF DELEGATED VIRTUAL NETWORKS, and a circuit shared with three teams needs three
    instances of this module rather than one key passed around. Reusing a key is not a shortcut -- it does not work.

    **THE CEILING IS TEN AUTHORIZATIONS PER CIRCUIT**, which is also therefore a ceiling of ten cross-subscription virtual
    networks. Worth knowing before a `for_each` over a growing list of consumers, because the tenth is not a soft limit to
    negotiate.
  EOT
}

output "reading_this_resource_is_reading_a_credential" {
  value       = true
  description = <<-EOT
    Always `true`. The authorization key is returned by a read of this resource, so **anyone who can refresh or plan this
    configuration can obtain a redeemable credential.**

    WHICH MAKES PLAN ACCESS CREDENTIAL ACCESS, and that belongs in a permissions decision rather than being discovered afterwards.
    `Microsoft.Network/expressRouteCircuits/authorizations/read` is enough, and it is included in Reader on the circuit's scope.

    AND "CIRCUIT OWNER" IS NOT A BUILT-IN ROLE. Microsoft defines it as any role holding
    `Microsoft.Network/expressRouteCircuits/authorizations/` write, read and delete -- which Contributor, Owner and Network
    Contributor all do. So the ability to issue and revoke cross-subscription access to this circuit comes bundled with ordinary
    Contributor and cannot be separated from it by choosing a narrower built-in role.
  EOT
}

output "bandwidth_is_shared_and_billed_to_the_circuit_owner" {
  value       = true
  description = <<-EOT
    Always `true`. Microsoft: connectivity and bandwidth charges for the circuit are applied to the circuit owner, and **all
    virtual networks share the same bandwidth**.

    SO ISSUING AN AUTHORIZATION GIVES AWAY CAPACITY YOU PAY FOR. The consuming subscription is billed nothing for the circuit and
    competes for the same bandwidth as every other connected network -- so a noisy delegated virtual network degrades the owner's
    own traffic, and no quota in this resource limits it.

    NEITHER HALF OF THAT IS VISIBLE IN A PLAN, and neither is a technical failure, which is why it is stated here: the decision to
    issue an authorization is a commercial and capacity decision as much as a networking one.
  EOT
}

output "nothing_updates_in_place_every_argument_is_force_new" {
  value       = true
  description = <<-EOT
    Always `true`. `name`, `resource_group_name` and `express_route_circuit_name` are **all** force-new. This resource has no
    in-place edit at all, which is why it has no `update` timeout.

    SO THERE IS NO SUCH THING AS ADJUSTING AN AUTHORIZATION. Every change is a destroy and create, the destroy deletes the peer's
    connection, and the create issues a **different key** that the peer must redeem again. That sequence needs coordinating with
    whoever holds the old key, not scheduling as a routine apply.
  EOT
}

output "this_resource_carries_no_tags" {
  value       = true
  description = <<-EOT
    Always `true`. `azurerm_express_route_circuit_authorization` exposes no `tags` attribute, so this module has no `tags`
    variable.

    A SCHEMA OMISSION RATHER THAN A MODULE ONE, stated so a reviewer looking for the library's usual tagging does not go hunting
    for a bug. It also means `name` is the only place to record who an authorization was issued to -- so name it accordingly.
  EOT
}
