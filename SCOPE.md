# SCOPE — terraform-azurerm-express-route-circuit-authorization

## Design intent

One authorization on an ExpressRoute circuit: a redeemable key that lets a virtual network in **another subscription** connect to
the circuit. This module owns that authorization.

**Issuing one is an act of delegation, not a configuration change.** Nothing about the circuit changes; what changes is who may use
it. Microsoft's terms for the two parties are "circuit owner" and "circuit user", and a circuit user is the owner of a virtual
network gateway outside the circuit's own subscription.

**Destroying it is the most consequential thing about it.** Microsoft states that revoking an authorization deletes **all link
connections from the subscription whose access was revoked**. So `terraform destroy` on this small record tears down a live network
connection in a subscription this configuration cannot see, does not manage, and will not mention in its plan. The plan reads like
removing an unused credential; the effect is that a peer virtual network loses its route to the on-premises network.

**Every argument is force-new, so there is no such thing as adjusting an authorization.** Any change is a destroy and create — the
destroy deletes the peer's connection, the create issues a **different key** the peer must redeem again. A leaked key therefore
cannot be rotated in place. The absent `update` timeout follows directly, and it creates the one input this module accepts silently
and wrongly: a four-key `timeouts` object drops `update` without an error.

**The key is a bearer credential and reading the resource returns it**, so plan access is credential access. That belongs in a
permissions decision rather than a discovery afterwards.

## In scope

- `azurerm_express_route_circuit_authorization` — keystone `this` (single).

## Out of scope / consumed by id

- **The ExpressRoute circuit** — `terraform-azurerm-express-route-circuit`, consumed as `express_route_circuit_name` **plus**
  `resource_group_name`, because this resource addresses its parent by name rather than by ID.
- **The circuit user's virtual network gateway and their connection** — in **another subscription**, deliberately absent from any
  composition here. `terraform-azurerm-virtual-network-gateway` is what they would use on their side, in their own configuration.
  Modelling them alongside this resource would imply this configuration manages them, which is precisely why a destroy is dangerous.
- **Redeeming the key**, which happens in the circuit user's subscription and is not a Terraform operation on this side.
- **Circuit peering** — **`terraform-azurerm-express-route-circuit-peering`**. Traffic will not flow once a connection exists
  unless peering is configured on the circuit, and both downstream consumers require a **private** peering specifically.
- **Connections you own** — `terraform-azurerm-express-route-gateway` and `terraform-azurerm-express-route-connection`. A gateway in
  the circuit's own subscription needs **no authorization at all**, which is worth stating because reaching for one by default is a
  common misreading.
- **The sibling with the identical shape** — `terraform-azurerm-express-route-port-authorization`. It authorises **creating a
  circuit** on an ExpressRoute Direct port, including cross-tenant, rather than connecting a virtual network. Each module validates
  against being handed the other's parent.
- **The bandwidth the peer consumes**, which no quota in this resource limits and which the circuit owner pays for.
- **Handing the key over securely**, which is an out-of-band process rather than a Terraform output.
- **Tagging**, which this resource does not have.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `name` | `string` | caller — force-new; **the only durable record of the recipient** |
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` output `name` — force-new |
| `express_route_circuit_name` | `string` | `terraform-azurerm-express-route-circuit` output **`name`** — force-new |
| `timeouts` | `object(...)` | caller — **three keys only; there is no `update`** |

> **The provider's documentation mislabels two of these.** It describes `name` as "the name of the ExpressRoute circuit" and
> `resource_group_name` as the group "in which to create the ExpressRoute circuit". Both are about the **authorization**; the
> circuit is `express_route_circuit_name`. This module follows the schema and the resource's behaviour, and says so in the variable
> descriptions.

> **There is no `tags` attribute** on this resource.

## Required Azure RBAC Roles / Permissions

| Operation | Role | Scope |
|---|---|---|
| Create or delete the authorization | **Contributor**, **Owner** or **Network Contributor** | the ExpressRoute circuit |
| **Read it — which returns the key** | **Reader** is sufficient | the authorization |
| Redeem the key and create the connection | the **circuit user's** own permissions | **their** subscription |
| Peer the circuit so traffic flows | **Contributor** | the circuit |

> **"Circuit owner" is not a built-in role and cannot be scoped down.** Microsoft defines it as any role holding
> `Microsoft.Network/expressRouteCircuits/authorizations/` **write, read and delete** — which Contributor, Owner and Network
> Contributor all include. So the ability to grant and revoke cross-subscription access to this circuit travels with ordinary
> Contributor, and separating "may configure the circuit" from "may give it away" requires a custom role definition.

> **Plan access is credential access.** The key is returned by a read, so `Reader` on this resource is enough to obtain something
> redeemable. Grant refresh or plan rights on this configuration accordingly.

## Azure Prerequisites

- **An existing ExpressRoute circuit**, and its name plus resource group.
- **Fewer than ten existing authorizations** on that circuit — the published ceiling.
- **A circuit user in the same cloud.** Microsoft does not support linking virtual networks between sovereign clouds and global
  Azure.
- **A secure out-of-band channel** for the key, so it need not travel through Terraform outputs.
- **Peering configured on the circuit**, or traffic will not flow once the connection exists.
- **Acceptance that the peer shares bandwidth the circuit owner pays for.**
- The caller configures the `provider "azurerm" { features {} }` block, auth, and subscription; this module declares
  none of these.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | The authorization's Resource ID. **The circuit user needs this too**, and it is not secret. | the circuit user, out of band |
| `name` / `resource_group_name` / `express_route_circuit_name` | Identity. All force-new. | review |
| `authorization_key` | **`sensitive`.** A bearer credential; not encrypted in state. | the circuit user — **prefer out of band** |
| `has_authorization_key` | Derived, **not** sensitive. Presence only, via `nonsensitive()`. | **compositions** |
| `authorization_use_status` | `Available` or `InUse`. | review |
| `is_redeemed` | Derived, case-insensitively. | **change review** |
| `destroying_this_deletes_the_peer_connection_in_another_subscription` | Always `true`. | **change review** |
| `an_authorization_is_valid_for_exactly_one_connection` | Always `true`. Ceiling of ten per circuit. | design review |
| `reading_this_resource_is_reading_a_credential` | Always `true`. | **permissions review** |
| `bandwidth_is_shared_and_billed_to_the_circuit_owner` | Always `true`. | **cost review** |
| `nothing_updates_in_place_every_argument_is_force_new` | Always `true`. | change review |
| `this_resource_carries_no_tags` | Always `true`. | tagging review |

> **One output is sensitive and one is deliberately not.** `authorization_key` is a credential; `has_authorization_key` is one bit
> about its existence, so a composition can assert an authorization exists without copying the key into its own state.

## Provider gotchas

- **Destroying this deletes the peer's link connections**, in a subscription this configuration cannot see.
- **Every argument is force-new**; there is no in-place edit and no `update` timeout. A four-key `timeouts` object drops `update`
  silently.
- **`authorization_key` is returned by a read**, so Reader is enough to obtain a redeemable credential.
- **An authorization is valid for exactly one connection**, and a circuit accepts **at most ten**.
- **The provider documentation mislabels `name` and `resource_group_name`.**
- **No `tags` attribute**, so `name` is the only record of the recipient.
- **The parent is addressed by name plus resource group, not by ID.**
- **Bandwidth is shared and billed to the circuit owner.**
- **Peering is a separate resource**, authored as `terraform-azurerm-express-route-circuit-peering`; without it, traffic does not flow.
- **`lifecycle` is not valid inside a `module` block**, so a caller cannot add `prevent_destroy`.

## Design decisions

- Per this module suite's single-primary-resource convention this is a standalone module with one resource.
- **The resource-shape diagram is SHARED with `terraform-azurerm-express-route-port-authorization`**, following this suite's rule
  that a pair of clones may share one and that the README should say so plainly rather than inventing distinctions a reader would
  then have to verify. The two resources genuinely have the same shape — three force-new arguments, the same two computed
  attributes, the same absent `tags` — differing in one argument name.
- **But they emphatically do not share a purpose, and the difference is stated rather than drawn.** A circuit authorization lets a
  circuit user attach a virtual network gateway to a circuit you own; a port authorization lets another subscription **or another
  Entra tenant create a circuit** on your Direct port. **So "true clones" is correct structurally and misleading semantically**, and
  each module carries the distinction in prose plus a dedicated output on the port side. Sharing a diagram is honest; sharing a
  description would not be.
- **`destroying_this_deletes_the_peer_connection_in_another_subscription` is the module's most consequential output** and qualifies
  under this suite's constant-output rule on every count: consequential, invisible in state, inferable from nothing else, and
  producing no error. It is also a new shape of blast radius for this library — the damage lands in a **different subscription**,
  which no plan in this one can show.
- **`authorization_key` is marked `sensitive` and the marking's limits are stated.** It redacts plan and CLI output and does not
  encrypt state, so the control that matters is an encrypted, access-controlled backend. This suite's standing rule is that implying
  otherwise is worse than not marking it at all.
- **And the module offers a presence-only alternative so a composition need not move the credential.**
  `has_authorization_key` is produced with `nonsensitive()`, because comparing a sensitive value yields a sensitive boolean that
  Terraform refuses to emit. **The unwrap was verified rather than assumed**, since `nonsensitive()` errors when its argument is not
  actually sensitive — evaluating the pattern confirmed the comparison is sensitive, that the unwrap succeeds, and that the result is
  not sensitive.
- **`reading_this_resource_is_reading_a_credential` is emitted because plan access is credential access**, which this suite's
  secret-handling rules require recording in the permissions table rather than leaving to be discovered after someone is granted plan
  rights. The related finding — that "circuit owner" is not a built-in role and cannot be narrowed without a custom role definition —
  is a **non-role row** in that table, the shape this library has settled on for a requirement RBAC cannot express.
- **`bandwidth_is_shared_and_billed_to_the_circuit_owner` is a cost and capacity fact rather than a technical one**, and it is
  emitted for the same reason the dedicated-host billing constant was: it is consequential, invisible in every plan, and not a
  failure anyone will be alerted to.
- **The wrong-parent check is a mirror-image guard.** A value naming an ExpressRoute **port** is rejected here, and the sibling
  rejects a value naming a **circuit** — each message naming the module the value belongs to and what that module authorises. Two
  structurally identical resources guarding each other is this suite's established pattern for confusable neighbours, applied again here.
- **The provider's documentation errors are contradicted explicitly rather than quietly followed.** Two of the three argument
  descriptions in the registry docs describe the circuit rather than the authorization; a caller reading them alongside this module
  would otherwise conclude one source is wrong, so the variable descriptions name the discrepancy.
- **The peer's gateway and connection are deliberately absent from every example.** They are in another subscription, so including
  them would imply a wiring this configuration does not have — and that absence is itself the explanation for why destroying an
  authorization is dangerous.
- All argument facts, the force-new behaviour of all three arguments, the two computed attributes, the three-timeout block and the
  absent `tags` are confirmed against the pinned provider schema and its documentation; the revocation behaviour, the
  one-connection-per-authorization rule, the ten-per-circuit ceiling, the "circuit owner" definition and its constituent
  permissions, the shared-bandwidth billing model and the sovereign-cloud restriction are grounded in Microsoft's own ExpressRoute
  documentation and the `Add-AzExpressRouteCircuitAuthorization` reference.
