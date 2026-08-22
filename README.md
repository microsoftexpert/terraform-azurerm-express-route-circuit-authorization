# ☁️ Azure **ExpressRoute Circuit Authorization** Terraform Module

> Issues an authorization on an ExpressRoute circuit — a redeemable key that lets a virtual network in **another subscription** connect to your circuit. Targets `hashicorp/azurerm ~> 4.0`.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC?logo=terraform)](https://developer.hashicorp.com/terraform)
[![azurerm](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![Module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](#)
[![Type](https://img.shields.io/badge/type-standalone-8957E5)](#)
[![Resources](https://img.shields.io/badge/1%20resource%20%2F%204%20inputs-2E7D32)](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/express_route_circuit_authorization)
[![Caveat](https://img.shields.io/badge/destroy%20deletes%20the%20peer's%20connection-B00020)](#-architecture-notes)

---

## 🧩 Overview

- ☁️ Creates one **`azurerm_express_route_circuit_authorization`** (the keystone `this`) — a delegation, not a configuration change.
- 🔴 **Destroying it deletes the peer's connection in *their* subscription.** Microsoft: "Revoking an authorization results in all link connections being deleted from the subscription whose access was revoked."
- 🔒 Emits `authorization_key` as `sensitive` — a bearer credential — and `has_authorization_key` as presence-only so a composition need not copy it.
- ⚠️ Records that **reading this resource returns the key**, so plan access is credential access.
- 📉 States that bandwidth is shared and billed to the circuit owner, and that **nothing here updates in place**.

> 💡 **Why it matters:** the plan for destroying this looks like removing an unused credential. What actually happens is that another team's virtual network loses its route to your on-premises network — and nothing in Terraform says so.

---

## ❤️ Support this project

If this module saves you time:

- ⭐ **Star the repository** — it helps others find it.
- 🤝 **Connect on LinkedIn:** [linkedin.com/in/microsoftexpert](https://linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

---

## 🗺️ Where this fits in the family

```mermaid
flowchart TB
  rg["terraform-azurerm-resource-group"]
  circ["terraform-azurerm-express-route-circuit"]
  mod["terraform-azurerm-express-route-circuit-authorization"]
  key["authorization_key  a bearer credential, handed over OUT OF BAND"]
  user["Circuit user in ANOTHER subscription"]
  gw["terraform-azurerm-virtual-network-gateway  theirs, not yours"]
  peer["terraform-azurerm-express-route-circuit-peering  needed before traffic flows"]
  sib["terraform-azurerm-express-route-port-authorization  same shape, different meaning"]

  rg -->|"name"| circ
  circ -->|"name as express_route_circuit_name"| mod
  mod -->|"issues"| key
  key -->|"redeemed once, for one virtual network"| user
  user -->|"attaches"| gw
  circ -->|"needs peering before traffic flows"| peer
  mod -.->|"do not confuse with"| sib

  classDef this fill:#0078D4,stroke:#004578,color:#ffffff;
  classDef keystone fill:#004578,stroke:#00243c,color:#ffffff;
  classDef neutral fill:#F3F2F1,stroke:#8A8886,color:#201F1E;
  class mod this;
  class circ keystone;
  class rg,key,user,gw,peer,sib neutral;
```

Everything to the right of the key is **outside this configuration**: the circuit user, their gateway, their subscription. That is the point of an authorization, and it is why a destroy here reaches further than the plan suggests. The dashed edge marks the sibling that shares this resource's exact shape and authorises something else entirely.

---

## 🧬 What this module builds

```mermaid
flowchart TB
  subgraph inputs["Inputs  three arguments, ALL force-new"]
    n["name  the only record of who a key went to"]
    rgn["resource_group_name"]
    pn["parent name  express_route_circuit_name OR express_route_port_name"]
  end

  res["azurerm_express_route_circuit_authorization.this  OR  azurerm_express_route_port_authorization.this"]

  subgraph outputs["Outputs"]
    oid["id  the redeemer needs this too, and it is not a secret"]
    okey["authorization_key  SENSITIVE, a bearer credential"]
    ohas["has_authorization_key  presence only, via nonsensitive"]
    ost["authorization_use_status  Available or InUse"]
    ored["is_redeemed  derived"]
    ocred["reading_this_resource_is_reading_a_credential"]
    ofn["nothing_updates_in_place_every_argument_is_force_new"]
  end

  n --> res
  rgn --> res
  pn --> res
  res --> oid
  res --> okey
  res --> ohas
  res --> ost
  res --> ored
  res --> ocred
  res --> ofn

  classDef this fill:#0078D4,stroke:#004578,color:#ffffff;
  classDef neutral fill:#F3F2F1,stroke:#8A8886,color:#201F1E;
  class res this;
  class n,rgn,pn,oid,okey,ohas,ost,ored,ocred,ofn neutral;
```

> ℹ️ **This shape diagram is shared with `terraform-azurerm-express-route-port-authorization`, because the two resources genuinely have the same shape** — the same three force-new arguments, the same computed `authorization_key` and `authorization_use_status`, the same absent `tags`, differing only in which parent argument they name. Inventing two diagrams would imply a difference a reader would then have to go and verify. **What they authorise is not the same**, and that difference is stated in prose and in a dedicated output rather than drawn.

| Resource | Cardinality | Purpose |
|---|---|---|
| `azurerm_express_route_circuit_authorization.this` | single | One authorization on a circuit: a name, the circuit, and a generated key. |

Three arguments, **all three force-new**. Both interesting attributes are computed.

---

## ✅ Provider / Versions

| Item | Value |
|---|---|
| Terraform | `>= 1.12.0` |
| Provider | `hashicorp/azurerm ~> 4.0` |
| Provider block | **None in this module.** The caller configures `provider "azurerm" { features {} }`, auth and subscription. |
| Module type | Standalone — one resource, no children. |

**Schema notes that bite:**

- 🔴 **Destroying this deletes the peer's link connections**, in a subscription this configuration cannot see.
- 🔴 **Every argument is force-new**, so there is no way to adjust an authorization — only to destroy and reissue, which produces a **different key**.
- 🔴 **`authorization_key` is returned by a read**, so anyone who can plan or refresh can obtain a redeemable credential.
- 🔴 **An authorization is valid for exactly one connection**, and a circuit accepts **at most ten**.
- 🔴 **The provider's documentation mislabels two arguments.** It describes `name` as "the name of the ExpressRoute circuit" and `resource_group_name` as the group "in which to create the ExpressRoute circuit"; both are about the **authorization**, and the circuit is `express_route_circuit_name`. This module follows the schema, not that text.
- ⚠️ **There is no `update` timeout**, only `create`, `read` and `delete`. A four-key `timeouts` object silently drops `update`.
- ⚠️ **No `tags` attribute**, so `name` is the only record of who a key was issued to.
- ⚠️ **The parent is addressed by name plus resource group, not by ID.** Two arguments must agree and nothing here can confirm it.
- ⚠️ **Bandwidth is shared and billed to the circuit owner**, so issuing an authorization gives away capacity you pay for.
- ⚠️ **`lifecycle` is not valid inside a `module` block**, so a caller cannot add `prevent_destroy`.

---

## 🔑 Required Azure RBAC Roles / Permissions

| Operation | Role | Scope |
|---|---|---|
| Create or delete the authorization | **Contributor**, **Owner** or **Network Contributor** | the ExpressRoute circuit |
| **Read it — which returns the key** | **Reader** is sufficient | the authorization |
| Redeem the key and create the connection | the **circuit user's** own permissions | **their** subscription |
| Peer the circuit so traffic flows | **Contributor** | the circuit |

> 🔴 **"Circuit owner" is not a built-in role, and that has a consequence worth planning for.** Microsoft defines it as any role holding `Microsoft.Network/expressRouteCircuits/authorizations/` **write, read and delete** — which Contributor, Owner and Network Contributor all include. So the ability to grant and revoke cross-subscription access to this circuit comes bundled with ordinary Contributor and **cannot be separated from it by choosing a narrower built-in role**. A custom role is the only way to split them.

> 🔴 **Plan access is credential access.** The key is returned by a read, so `Reader` on this resource is enough to obtain something redeemable. Grant refresh or plan rights on this configuration accordingly.

---

## Azure Prerequisites

- **An existing ExpressRoute circuit**, and its name plus resource group.
- **Fewer than ten existing authorizations** on that circuit.
- **A circuit user to give the key to** — an owner of a virtual network gateway in another subscription, in the same cloud. Microsoft does not support linking virtual networks between sovereign clouds and global Azure.
- **A way to hand the key over out of band**, so it does not have to travel through Terraform outputs.
- **Peering configured on the circuit**, or traffic will not flow once the connection exists.
- **Acceptance that the peer shares your bandwidth and you pay for it.**
- The caller configures the `provider "azurerm" { features {} }` block, auth, and subscription; this module declares none of these.

---

## 📁 Module Structure

```text
terraform-azurerm-express-route-circuit-authorization/
├── providers.tf     # required_version + pinned azurerm; no provider block
├── variables.tf     # 4 inputs: name, resource_group_name, express_route_circuit_name, timeouts
├── main.tf          # the keystone `this` + the redemption and key-presence locals
├── outputs.tf       # id first, then the sensitive key, then the facts that produce no error
├── README.md        # this file
├── SCOPE.md         # the cross-module contract
├── LICENSE          # MIT
└── .gitignore
```

---

## ⚙️ Quick Start

```hcl
provider "azurerm" {
  features {}
}

module "payments_vnet_authorization" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit-authorization.git?ref=v1.0.0"

  name                       = "auth-payments-vnet"
  resource_group_name        = "rg-expressroute-prod"
  express_route_circuit_name = "er-circuit-prod"
}

output "key_was_issued" {
  # Presence only -- the key itself is deliberately not routed through an output here.
  value = module.payments_vnet_authorization.has_authorization_key
}
```

> 💡 **Name it for who redeems it.** There are no tags on this resource, so `name` is the only record of which key went where — and a circuit accumulates one authorization per consuming virtual network.

> 🔒 **Read the key out of band** with `az network express-route auth list`, rather than through a Terraform output that copies it into another state file.

---

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source |
|---|---|---|
| `name` | `string` | caller — force-new; **the only record of the recipient** |
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` output `name` — force-new |
| `express_route_circuit_name` | `string` | `terraform-azurerm-express-route-circuit` output **`name`** — force-new |
| `timeouts` | `object(...)` | caller — **three keys only** |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | The authorization's Resource ID. **The circuit user needs this too**, and it is not secret. | the circuit user, out of band |
| `name` / `resource_group_name` / `express_route_circuit_name` | Identity. All force-new. | review |
| `authorization_key` | **`sensitive`.** A bearer credential. | the circuit user — **prefer out of band** |
| `has_authorization_key` | Derived, not sensitive. **Presence only.** | **compositions** |
| `authorization_use_status` | `Available` or `InUse`. | review |
| `is_redeemed` | Derived. | **change review** |
| `destroying_this_deletes_the_peer_connection_in_another_subscription` | Always `true`. | **change review** |
| `an_authorization_is_valid_for_exactly_one_connection` | Always `true`. | design review |
| `reading_this_resource_is_reading_a_credential` | Always `true`. | **permissions review** |
| `bandwidth_is_shared_and_billed_to_the_circuit_owner` | Always `true`. | **cost review** |
| `nothing_updates_in_place_every_argument_is_force_new` | Always `true`. | change review |
| `this_resource_carries_no_tags` | Always `true`. | tagging review |

---

## 📚 Example Library

<details><summary><strong>1 · Minimal call</strong></summary>

```hcl
module "authorization" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit-authorization.git?ref=v1.0.0"

  name                       = "auth-payments-vnet"
  resource_group_name        = "rg-expressroute-prod"
  express_route_circuit_name = "er-circuit-prod"
}
```

> ℹ️ Three arguments is the whole resource. Everything else about it is computed, and all three are force-new.

</details>

<details><summary><strong>2 · Wired to the circuit module</strong></summary>

```hcl
module "circuit" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit.git?ref=v1.0.0"

  name                = "er-circuit-prod"
  resource_group_name = module.rg.name
  location            = "eastus2"
}

module "authorization" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit-authorization.git?ref=v1.0.0"

  name                       = "auth-payments-vnet"
  resource_group_name        = module.rg.name
  express_route_circuit_name = module.circuit.name
}
```

> 💡 **Pass the circuit's `name`, not its `id`.** This resource addresses its parent by name plus resource group — the older azurerm pattern — so wiring the output is what gives Terraform an ordering edge and keeps the two arguments consistent.

</details>

<details><summary><strong>3 · Handing the key over without routing it through Terraform</strong></summary>

```hcl
output "authorization_id_for_the_peer" {
  description = "Not a secret. The circuit user needs this alongside the key."
  value       = module.authorization.id
}

output "key_was_issued" {
  description = "Presence only, so no credential is copied into a consuming state file."
  value       = module.authorization.has_authorization_key
}
```

Then read the key once, out of band:

```bash
az network express-route auth list \
  --circuit-name "er-circuit-prod" -g "rg-expressroute-prod" \
  --query "[?name=='auth-payments-vnet'].authorizationKey" -o tsv
```

> 🔒 **This is the recommended pattern.** Every configuration that reads `authorization_key` copies the credential into its own state as well — so a composition that only needs to know an authorization exists should consume `has_authorization_key` instead.

</details>

<details><summary><strong>4 · Reading the key through Terraform, if you must</strong></summary>

```hcl
output "authorization_key" {
  description = "Bearer credential. Redacted in plan output; NOT encrypted in state."
  value       = module.authorization.authorization_key
  sensitive   = true
}
```

> ⚠️ **`sensitive = true` redacts plan and CLI output. It does not encrypt state.** The key is written to the state file in plaintext, so the control that actually matters is an encrypted, access-controlled remote backend — never a local state file in a repository.

> 🔒 **Treating the marking as protection is worse than not marking it**, because it invites relaxing the control that does the work. Note the output above must itself be declared `sensitive`, or Terraform refuses the configuration.

</details>

<details><summary><strong>5 · Checking whether a key has been redeemed</strong></summary>

```hcl
output "still_an_outstanding_invitation" {
  value = !module.authorization.is_redeemed
}

output "raw_status" {
  value = module.authorization.authorization_use_status
}
```

```text
still_an_outstanding_invitation = true
raw_status                      = "Available"
```

> 💡 **An `Available` key outstanding for months is worth closing.** It is either a delegation nobody took up or a credential sitting in someone's inbox, and both are reasons to destroy the authorization while destroying it is still free.

> ℹ️ **`is_redeemed` compares case-insensitively**, because the value is ARM's string passed through unchanged and this module does not control its casing.

</details>

<details><summary><strong>6 · Before you destroy one</strong></summary>

```hcl
output "read_this_before_destroying" {
  value = {
    peer_connection_dies = module.authorization.destroying_this_deletes_the_peer_connection_in_another_subscription
    currently_in_use     = module.authorization.is_redeemed
  }
}
```

> 🔴 **A destroy here is a change to another team's network.** Microsoft: "Revoking an authorization results in all link connections being deleted from the subscription whose access was revoked." The plan will show one small record being removed; the effect is that a peer virtual network loses its route on-premises.

> ⚠️ **Check `is_redeemed` first.** A `false` means nobody built on it and the destroy is genuinely cheap. A `true` means coordinating with the peer.

</details>

<details><summary><strong>7 · There is no rotation, only reissue</strong></summary>

```hcl
module "authorization" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit-authorization.git?ref=v1.0.0"

  # Changing ANY of these three replaces the resource -- there is no in-place edit.
  name                       = "auth-payments-vnet-2026"
  resource_group_name        = module.rg.name
  express_route_circuit_name = module.circuit.name
}

output "nothing_is_editable" {
  value = module.authorization.nothing_updates_in_place_every_argument_is_force_new
}
```

> ⚠️ **A leaked key cannot be rotated in place.** Every argument is force-new, so replacing it means a destroy — which deletes the peer's connection — followed by a create that issues a **different key** the peer must redeem again. That is a coordinated change, not a routine apply.

> 💡 **If the peer has not redeemed yet, reissuing is painless.** `is_redeemed` tells you which situation you are in.

</details>

<details><summary><strong>8 · One authorization per consuming virtual network</strong></summary>

```hcl
variable "consuming_vnets" {
  type    = set(string)
  default = ["payments", "reporting", "identity"]
}

module "authorization" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit-authorization.git?ref=v1.0.0"
  for_each = var.consuming_vnets

  name                       = "auth-${each.key}-vnet"
  resource_group_name        = module.rg.name
  express_route_circuit_name = module.circuit.name
}

output "authorizations_issued" {
  description = "Name to recipient, since there are no tags to record it."
  value       = { for key, mod in module.authorization : key => mod.name }
}
```

> ⚠️ **An authorization is valid for exactly one connection**, so a key cannot be shared between virtual networks — three consumers need three authorizations. Reusing one is not a shortcut; it does not work.

> 🔴 **The ceiling is ten per circuit**, which is therefore a ceiling of ten cross-subscription virtual networks. Not a soft limit to negotiate.

</details>

<details><summary><strong>9 · What the parent-name validation rejects</strong></summary>

```hcl
# Rejected — a Resource ID where a name belongs.
express_route_circuit_name = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg"

# Rejected — this names an ExpressRoute Direct PORT, not a circuit. The sibling
# resource is structurally identical, so the mix-up is easy and detectable.
express_route_circuit_name = "expressRoutePorts/my-direct-port"

# Accepted.
express_route_circuit_name = "er-circuit-prod"
```

> ℹ️ **The port check is a mirror-image guard.** `terraform-azurerm-express-route-port-authorization` validates the reverse — a circuit name where a port belongs — so the two modules guard each other and each message names where the value actually belongs.

</details>

<details><summary><strong>10 · The permissions consequence of the key being readable</strong></summary>

```hcl
output "permissions_review" {
  value = {
    plan_access_is_credential_access = module.authorization.reading_this_resource_is_reading_a_credential
    bandwidth_is_yours_to_pay_for    = module.authorization.bandwidth_is_shared_and_billed_to_the_circuit_owner
  }
}
```

> 🔴 **Reader is enough to obtain a redeemable key**, so anyone who can refresh or plan this configuration can hand out access to your circuit. Decide that when granting plan rights, not afterwards.

> 🔴 **And "circuit owner" is not a role you can scope down.** Microsoft defines it as anything holding write, read and delete on `authorizations` — which Contributor and Network Contributor both do. Splitting "can configure the circuit" from "can delegate the circuit" needs a custom role.

</details>

<details><summary><strong>11 · The bandwidth you are giving away</strong></summary>

```hcl
module "circuit" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit.git?ref=v1.0.0"

  name                = "er-circuit-prod"
  resource_group_name = module.rg.name
  location            = "eastus2"
}

module "authorization" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit-authorization.git?ref=v1.0.0"

  name                       = "auth-reporting-vnet"
  resource_group_name        = module.rg.name
  express_route_circuit_name = module.circuit.name
}

output "cost_review" {
  value = module.authorization.bandwidth_is_shared_and_billed_to_the_circuit_owner
}
```

> ⚠️ **All connected virtual networks share the circuit's bandwidth, and the circuit owner pays for it.** The consuming subscription is billed nothing for the circuit, so a noisy delegated network degrades your own traffic with no quota in this resource to limit it.

> 💡 **Neither half of that is a technical failure, which is why it is an output.** Issuing an authorization is a capacity and commercial decision as much as a networking one.

</details>

<details><summary><strong>12 · 🏗️ End-to-end composition — a circuit shared with three teams</strong></summary>

```hcl
provider "azurerm" {
  features {}
}

module "rg" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"

  name     = "rg-expressroute-prod"
  location = "eastus2"

  tags = { environment = "prod" }
}

# 1 · The circuit. Tag here; authorizations have no tags.
module "circuit" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit.git?ref=v1.0.0"

  name                = "er-circuit-prod"
  resource_group_name = module.rg.name
  location            = "eastus2"

  tags = { environment = "prod", cost_owner = "network-platform" }
}

# 2 · This module, once per consuming virtual network. Each key is good for one
#     connection, and the circuit accepts at most ten.
module "authorization" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit-authorization.git?ref=v1.0.0"
  for_each = toset(["payments", "reporting", "identity"])

  name                       = "auth-${each.key}-vnet"
  resource_group_name        = module.rg.name
  express_route_circuit_name = module.circuit.name
}

# 3 · A gateway YOU own needs no authorization at all -- it is in the same
#     subscription as the circuit, so it connects directly.
module "express_route_gateway" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-gateway.git?ref=v1.0.0"

  name                = "ergw-platform"
  resource_group_name = module.rg.name
  location            = "eastus2"
  virtual_hub_id      = var.platform_virtual_hub_id
  scale_units         = 1
}

# The circuit's private peering -- now a module in this library, so it is wired
# rather than passed in as an opaque id.
module "private_peering" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-circuit-peering.git?ref=v1.0.0"

  express_route_circuit_name = module.circuit.name
  resource_group_name        = module.rg.name

  peering_type = "AzurePrivatePeering"
  vlan_id      = 100

  primary_peer_address_prefix   = "10.0.0.0/30"
  secondary_peer_address_prefix = "10.0.0.4/30"
}

module "own_gateway_connection" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-express-route-connection.git?ref=v1.0.0"

  name                             = "erc-platform"
  express_route_gateway_id         = module.express_route_gateway.id
  express_route_circuit_peering_id = module.private_peering.id
}

output "hand_these_over_out_of_band" {
  description = "IDs are not secret. Read each key with `az network express-route auth list`."
  value = {
    for key, mod in module.authorization : key => {
      authorization_id = mod.id
      key_was_issued   = mod.has_authorization_key
      redeemed         = mod.is_redeemed
    }
  }
}

output "before_any_destroy" {
  value = module.authorization["payments"].destroying_this_deletes_the_peer_connection_in_another_subscription
}
```

Where `var.platform_virtual_hub_id` is a Virtual WAN hub ID. The circuit peering is now wired from **`terraform-azurerm-express-route-circuit-peering`** rather than passed in, so the whole chain is expressed in one configuration.

> ⚠️ **The peers' virtual networks and gateways are deliberately absent from this composition**, because they are in other subscriptions. Modelling them here would imply this configuration manages them; it does not, which is precisely why a destroy in step 2 is dangerous.

> 💡 **Step 3 exists to make the contrast concrete.** A gateway in the circuit's own subscription connects with no authorization — authorizations are only for crossing a subscription boundary.

> ⚠️ **`hand_these_over_out_of_band` carries no keys on purpose.** It reports that each key exists and whether it has been used, leaving the credential itself to be read once from the CLI.

</details>

---

## 📥 Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `name` | `string` | — | **Required.** Force-new. The only record of the recipient. |
| `resource_group_name` | `string` | — | **Required.** Force-new. |
| `express_route_circuit_name` | `string` | — | **Required.** Force-new. Rejects a port name. |
| `timeouts` | `object(...)` | `null` | **Three keys only** — no `update`. A fourth is silently dropped. |

<details><summary><strong>Full schemas</strong></summary>

```hcl
variable "name" { type = string }

variable "resource_group_name" { type = string }

# Rejects a Resource ID, and rejects a value naming an ExpressRoute PORT.
variable "express_route_circuit_name" { type = string }

# NOTE three keys, not four -- this resource has no update.
variable "timeouts" {
  type = object({
    create = optional(string)
    read   = optional(string)
    delete = optional(string)
  })
  default = null
}
```

> ℹ️ **There is no `tags` variable**, because the resource has no `tags` attribute.

</details>

---

## 🧾 Outputs

| Output | Type | Notes |
|---|---|---|
| `id` | `string` | The Resource ID. The peer needs it; not a secret. |
| `name` | `string` | Force-new. |
| `resource_group_name` | `string` | Force-new. |
| `express_route_circuit_name` | `string` | Force-new. |
| `authorization_key` | `string` | **`sensitive`.** A bearer credential. Not encrypted in state. |
| `has_authorization_key` | `bool` | Derived, not sensitive. **Presence only.** |
| `authorization_use_status` | `string` | `Available` or `InUse`. |
| `is_redeemed` | `bool` | Derived. |
| `destroying_this_deletes_the_peer_connection_in_another_subscription` | `bool` | Always `true`. **Read this one.** |
| `an_authorization_is_valid_for_exactly_one_connection` | `bool` | Always `true`. |
| `reading_this_resource_is_reading_a_credential` | `bool` | Always `true`. |
| `bandwidth_is_shared_and_billed_to_the_circuit_owner` | `bool` | Always `true`. |
| `nothing_updates_in_place_every_argument_is_force_new` | `bool` | Always `true`. |
| `this_resource_carries_no_tags` | `bool` | Always `true`. |

> 🔒 **One output is sensitive and one is deliberately not.** `authorization_key` is a credential; `has_authorization_key` is one bit about its existence, unwrapped with `nonsensitive()` so a composition can assert an authorization exists without copying the key into its own state.

---

## 🧠 Architecture Notes

**Issuing an authorization is an act of delegation, not a configuration change.** It generates a key that lets someone in another subscription attach a virtual network gateway to your circuit — Microsoft's terms for the two parties are "circuit owner" and "circuit user". Nothing about the circuit itself changes; what changes is who may use it.

**Which is why destroying this resource is the most consequential thing about it.** Microsoft states that revoking an authorization deletes all link connections from the subscription whose access was revoked. So `terraform destroy` on a small authorization record tears down a live network connection in a subscription this configuration cannot see, does not manage, and will not mention in its plan. The plan reads like removing an unused credential; the effect is that a peer virtual network loses its route to your on-premises network. `is_redeemed` is the check that distinguishes a free destroy from an expensive one, and because `lifecycle` is unavailable inside a `module` block, a `CanNotDelete` management lock on the circuit is the only real guard.

**Every argument is force-new, so there is no such thing as adjusting an authorization.** Any change is a destroy and create — the destroy deletes the peer's connection, and the create issues a *different* key that the peer must redeem again. That also means a leaked key cannot be rotated in place. The absence of an `update` timeout is a direct consequence, and it creates the one input this module accepts silently and wrongly: a four-key `timeouts` object drops `update` without an error, because object-type conversion discards attributes the type does not declare.

**The key is a bearer credential and reading the resource returns it.** `authorization_key` is marked `sensitive`, which redacts plan and CLI output and does **not** encrypt state — the key is in the state file in plaintext, so the control that matters is an encrypted, access-controlled backend. More importantly, `Reader` on the authorization is enough to obtain the key, so plan access is credential access and belongs in a permissions decision rather than a discovery afterwards. This module therefore also emits `has_authorization_key`, a presence-only boolean produced with `nonsensitive()`, so a composition can assert that a key was issued without copying it. Note the unwrap is required rather than stylistic: comparing a sensitive value yields a sensitive boolean, which Terraform refuses to emit as an output.

**"Circuit owner" is not a role, and it cannot be scoped down.** Microsoft defines it as any role holding write, read and delete on `Microsoft.Network/expressRouteCircuits/authorizations/` — which Contributor, Owner and Network Contributor all include. So the ability to delegate and revoke cross-subscription access travels with ordinary Contributor on the circuit, and separating "may configure the circuit" from "may give it away" requires a custom role definition.

**The provider's documentation mislabels two of the three arguments**, describing `name` as the circuit's name and `resource_group_name` as the group in which to create the circuit. Both are about the authorization. This module follows the schema and the resource's behaviour, and says so in the descriptions, because a caller reading the registry docs alongside this module would otherwise conclude one of them is wrong.

**Capacity and cost travel with the delegation and appear nowhere in a plan.** Connectivity and bandwidth charges fall on the circuit owner, and all connected virtual networks share the same bandwidth — so an authorization gives away capacity you pay for, with nothing in this resource to limit the consumer's share. Neither is a technical failure, which is exactly why both are stated as outputs.

**There are no tags**, so `name` is the only durable record of who a key was issued to. With a ceiling of ten authorizations per circuit and one per virtual network, a naming convention is doing real work here rather than being cosmetic.

---

## 🧱 Design Principles

| Concern | This module's position | Why |
|---|---|---|
| The key | **`sensitive = true`**, with state's limits stated plainly. | It is a bearer credential; implying `sensitive` encrypts state is worse than not marking it. |
| Routing the key through Terraform | **Discouraged**, with `has_authorization_key` offered instead. | Every consuming configuration that reads it copies the credential into its own state. |
| Presence flag | `nonsensitive()` at the point of use. | A comparison against a sensitive value is itself sensitive and cannot be emitted. |
| Destroy | Named in an output, with the peer's subscription spelled out. | The plan understates it, and no Terraform signal exists. |
| Plan permissions | Named as a non-role row in the RBAC table. | Reader returns the key, so plan access is credential access. |
| Force-new everywhere | Named in an output, with the reissue sequence explained. | `lifecycle` is unavailable to a module caller. |
| The wrong parent | **Rejected**, with the sibling module named. | The port resource is structurally identical; the mix-up is plausible and catchable. |
| Provider doc errors | Contradicted explicitly in the descriptions. | Following the docs over the schema would mislabel two arguments. |
| Cost and capacity | Reported, never chosen. | Sharing bandwidth you pay for is a commercial decision, not a module's. |
| `tags` | **Absent, and the absence is stated.** | The schema has no `tags`; `name` carries the record instead. |

---

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
```

Pin the module with `?ref=v1.0.0` — never a branch. Plan-only; a human applies from CI.

**Then, outside Terraform:**

```bash
# 1 · Read the key once and hand it over securely.
az network express-route auth list \
  --circuit-name "er-circuit-prod" -g "rg-expressroute-prod" \
  --query "[].{name:name, status:authorizationUseStatus}" -o table

# 2 · Before any destroy, confirm nothing is redeemed.
terraform output -json | jq '.authorizations'

# 3 · The circuit user redeems it in THEIR subscription.
#     az network vpn-connection create ... --authorization-key "<key>"
```

---

## 🧪 Testing

**What the offline gate proves:** that the configuration parses against the pinned provider, that formatting is canonical, and — via `terraform console` with variables files — that every `validation {}` fires on the input it targets. Proved with a failing value each: a Resource ID in `name`, `resource_group_name` and `express_route_circuit_name`; an empty string in each of those three; and a value naming an ExpressRoute **port** in `express_route_circuit_name`. Proved as accepted: a complete, realistic call.

**The sensitivity handling was verified rather than assumed**, because `nonsensitive()` errors if its argument is not actually sensitive. Evaluating the pattern in `terraform console` confirmed that a comparison against a sensitive value **is** sensitive, that `nonsensitive()` unwraps it successfully, and that the result is no longer sensitive — so `has_authorization_key` is a genuine presence flag rather than a construct that would fail at plan time.

**`authorization_key`, `authorization_use_status`, `has_authorization_key` and `is_redeemed` are computed by Azure**, so their values cannot be evaluated offline — only the expressions that derive them.

**What only an apply exercises:** whether the circuit exists in that resource group, whether the ten-authorization ceiling has been reached, and what key Azure generates.

**What no Terraform run exercises at all:** whether the key reached the right person, whether the circuit user redeemed it, whether peering is configured so traffic actually flows, and how much of your bandwidth the peer consumes.

---

## 💬 Example Output

```text
Outputs:

an_authorization_is_valid_for_exactly_one_connection = true
authorization_key = <sensitive>
authorization_use_status = "Available"
bandwidth_is_shared_and_billed_to_the_circuit_owner = true
destroying_this_deletes_the_peer_connection_in_another_subscription = true
express_route_circuit_name = "er-circuit-prod"
has_authorization_key = true
id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-expressroute-prod/providers/Microsoft.Network/expressRouteCircuits/er-circuit-prod/authorizations/auth-payments-vnet"
is_redeemed = false
name = "auth-payments-vnet"
nothing_updates_in_place_every_argument_is_force_new = true
reading_this_resource_is_reading_a_credential = true
resource_group_name = "rg-expressroute-prod"
this_resource_carries_no_tags = true
```

---

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `express_route_circuit_name looks like it names an ExpressRoute PORT` | The sibling resource's parent was passed. | Use `terraform-azurerm-express-route-port-authorization` for a port. |
| `looks like a Resource ID` on any argument | An ID where a name belongs. | This resource addresses its parent by name plus resource group. |
| A `timeouts` key is ignored | `update` was passed; this resource has only three timeouts. | Remove it. Object conversion drops it silently. |
| Apply fails: circuit not found | The name and resource group do not agree. | Wire both from `terraform-azurerm-express-route-circuit`. |
| Apply fails adding another authorization | The ten-per-circuit ceiling. | Use another circuit, or reclaim an unredeemed authorization. |
| Terraform refuses the output | `authorization_key` was re-emitted without `sensitive = true`. | Mark the consuming output sensitive, or use `has_authorization_key`. |
| The peer says the key does not work | The key was reissued, or it was already redeemed for another virtual network. | An authorization is valid for exactly one connection; issue a fresh one. |
| A destroy took down the peer's connectivity | Revoking an authorization deletes their link connections. | Expected. Check `is_redeemed` before destroying; use a lock to prevent a repeat. |
| Connection exists but no traffic flows | The circuit has no peering configured. | Configure peering on the circuit — a separate resource. |
| The peer's traffic degrades yours | All connected virtual networks share the circuit's bandwidth. | Nothing in this resource limits it; resize the circuit or separate the workloads. |
| No `tags` argument accepted | The resource has no `tags` attribute. | Tag the circuit; use `name` to record the recipient. |

---

## 🔗 Related Docs

- [`azurerm_express_route_circuit_authorization` provider reference](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/express_route_circuit_authorization)
- [Microsoft Learn — Connect a virtual network to an ExpressRoute circuit (portal)](https://learn.microsoft.com/azure/expressroute/expressroute-howto-linkvnet-portal-resource-manager)
- [Microsoft Learn — Connect a virtual network to a circuit in a different subscription (CLI)](https://learn.microsoft.com/azure/expressroute/expressroute-howto-linkvnet-cli)
- [Microsoft Learn — Add-AzExpressRouteCircuitAuthorization](https://learn.microsoft.com/powershell/module/az.network/add-azexpressroutecircuitauthorization)
- Parent: **`terraform-azurerm-express-route-circuit`** — supplies `express_route_circuit_name`.
- Sibling: **`terraform-azurerm-express-route-port-authorization`** — **structurally identical, semantically different**: it authorises *creating a circuit* on an ExpressRoute Direct port, including cross-tenant. The two modules share a resource-shape diagram and nothing else.
- Sibling: **`terraform-azurerm-express-route-gateway`** and **`terraform-azurerm-express-route-connection`** — the gateway side, for connections you own.
- Sibling: **`terraform-azurerm-virtual-network-gateway`** — what a circuit user attaches on their side, in their subscription.
- Sibling: **`terraform-azurerm-express-route-circuit-peering`** — the circuit's peering, which must exist before traffic flows. Global Reach and gateway connections both consume its `id`, and both require a **private** peering.
- This module's [`SCOPE.md`](./SCOPE.md).

---

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
