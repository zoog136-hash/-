# Current original item DTO and supply boundary

Implementation only; **unexecuted and unverified**. No new parser/test/game/
render/integrity/quality/CI command was run. These changes do not increase the
historical 58/146 verified item-path figure or establish current gameplay use.

## Original input and existing game calls

This adopts data271 `3c7ea50e121004c30c5ff640000d85487f2d92fb` drop membership
and `da81a4710a4b76b966f76ed9cdea28b20b59114d` ItemData/market leaf references.
The existing shared current523 archive reader owns original row loading, pins
and dummy exclusions. No old monster BIN/sidecar is an automatic final input.

`patch523_monster_drops.definition_id(id)` now passes the original typed
ItemData result to `current523_native_item_projection.record(definition)`.
The DTO retains original ItemClass/category/grade/equipment-slot/class/bonus
relations and current archive identity. Slot/stat/HP/MP mappings are a bounded
port of the already public `tools/monsters/patch523_item_definitions.py` at
`3c7ea50e` (blob `2b58180b22d1be96004e13398f59a5fa6d563d4d`).

The projection maps the existing known flat/percentage equipment fields,
weapon/two-hand metadata and HP/MP dice formulas. The existing equipment
stat call also reads current original ItemEnchantBonus/Bonus/BonusType/Unit
relations by exact group, enhancement level, blessing and application fields;
it retains the public compiler's stat/divisor mapping without old sidecars. It retains unsupported bonus
IDs and conditional clauses as partial. Other buffs, cards, bags, book learning,
invokes and full spell effects do not become implemented by this DTO. Missing
source references/labels/unsupported slots remain explicit holds. Actual source
IconID/Sprite references are exposed to image/Sprite owners without generating
pixels or claiming their delivery.

DeleteTime joins use original DateTimes_Korean rows or the existing compiler's
literal-date representation. No source timezone is inferred; existing caller
clock policy is retained. Region/server/unknown date conditions stay pending.

## Registration and crafting

World's existing `register_catalog` registers actual normal, non-dummy original
DTOs and retains unresolved/colliding identities. Counts are produced only when
that runtime executes; no 30,398 registration success is asserted here.
`patch523_craft_catalog.available()` now reads this original input rather than
automatically selecting old full/partial BIN files. Former readers/installers
are retained for historical reference only.

The actual registered record's full original row, archive and typed slot/class/
level identity can take precedence in the existing rules projection. It does
not forge the old `full_native_supplement`/38ee/30,398 marker. An actual catalog
registration is still distinct from material selection, recipe execution,
equipment effects or a successful save.

`stage_source_item_grants` retains its four-field grant input, supplier-origin
argument and full inventory/item_instances/gold candidate output. Current native
equipment uses the existing physical UUID/blessing/enchant/supplier proof path;
Adena uses the existing bounded gold wallet. Reviewed awakening supplies use
their current schema2 quantity owner. Supported original HP/MP potions now use the quantity owner described below.
Other new non-equipment native stacks remain held until their quantity/use
owner is connected; they are not published as name-only balances or treated
as completed effects.

## Real NPC, floor and save calls

Monster setup supplies its already admitted current NPC registry to the public
drop identity reader. Current NpcItemDropView membership reaches the existing
host drop chance/order/count code. Native bindings require exact registered
current DTOs, supported physical/wallet owners and all source conditions. No
drop rate or quantity is inferred from membership. The actual kill caller passes
its existing clock offset for date eligibility; an absent context holds a dated
candidate.

The existing source-ground owner stages floor removal, physical equipment or
reviewed supply, wallet/inventory and receipt in its existing single save.
Schema4 source receipts identify the original archive/projection marker, not
the historical BIN. Locked/distant/unavailable/changed/duplicate/failing inputs
remain within the existing guarded transaction; no execution pass is claimed.

The actual Monster setup path also delegates its view to Sprite272's published
`current523_source_bank_view.configure_admitted(record, admission)` when that
separate implementation is integrated. The old view is not a final fallback.
Missing module/config/action/pixels rejects this source spawn. No renderer was
duplicated here.

## Existing ownership and marker ABI

The new source-item catalog marker is schema4, with its actual original archive
SHA and explicit projection scope. It does not masquerade as schema3/38ee.
The equipment identity consumer and quest provider accept that exact source
contract while retaining full raw-row/variant/source checks. New quest use
records the actual current input fingerprint; the common consumption owner
continues preserving a prior immutable first-use fingerprint.

Old catalog markers are retained in `source_item_catalog_history`. The normal
save path requires a byte-preserving backup before its first source-mode change.
There was no game load, save rewrite, migration or backup execution in this turn.
The old full-catalog bulk physical-record migration remains disabled in the new
input mode. Definition views may resolve only the exact saved item identity;
unknown aliases or missing definitions are held, not renamed or regranted.

Historical schema1 awakening issuance can consult retained exact sidecars only
as old issuance evidence, and only with current full-row agreement. This is
not a final definition/effect fallback or an installation prerequisite for new
schema2 supplies. Originals, prior packs and the immutable 811/822 saves remain
preserved.

Other non-equipment quantity/use bridges, native effects and actual new
UI/image/Sprite/bank installation remain incomplete. The prior Main47
and receipt735 checks belong solely to ea838f6b and do not validate this code.

## Supported HP/MP physical stacks (later implementation, unverified)

`current523_native_stack` adds quantity ownership only where the existing exact
HP metadata or unrestricted MP dice owner represents the full use conditions.
The generic supplier and real source floor acquisition stage an actual random
physical ID, original archive/full ItemClass/blessing/supplier receipt and an
immutable granted quantity. The remaining and used quantities stay separate.
No historical name-only stock or quest receipt is converted into this schema.

Actual inventory selection, consumable quick-use and direct healing dispatch
join this owner before older name-based consumers. Selection/locks/current
source class/level/date/service/invisibility/life/cooldown conditions are
rechecked; missing proof preserves same-name legacy stock. The private RNG
candidate uses original HP/MP dice and existing host healing modifiers, NPC
healing and cooldown hooks. It does not advance live RNG before saving.

A single sealed save candidate contains physical remainder/removal, inventory
debit, immutable source receipt plus used/remaining ledger, HP/MP, cooldowns and
RNG state. The existing shared vital/RNG writer recognizes only that exact
in-memory candidate. Source quantity state/transition guards participate in the
existing save/load boundary; unrelated or completed receipt changes are held.
Save error retains live state and blocks another write/use until load, since
an error can follow an uncertain durable write. Live adoption occurs only after
confirmed success. Source effect sprite IDs go to the existing emitter only.

The normal physical synchronizer does not manufacture or prune these stacks.
Their floor splitting and partial warehouse transfer remain explicitly held.
Whole selected warehouse bundles now use the typed transfer described below;
no whole stack is moved while inventory decrements one.
This is a host ownership safety hold, not a claim that the source item forbids
storage or dropping. Other native materials/bags/books/effects remain outside
this narrow quantity/use connection. No new run, test, save or pass is claimed.

## Current source physical crafting materials (subsequent unverified connection)

The same quantity owner now admits normal current original `material` DTOs that
have actual ItemCraftInput relations, preserving unresolved effects as partial.
Acquisition is not standalone use/effect completion. The original supplier/floor
path creates physical quantity receipts; no balance is backfilled into ownership.

The existing selected-material API accepts its six-field shape with either the
original `quest_reward_receipt` or `source_native_stack_receipt`, never both.
Original material-row selection remains distinct from physical ID selection.
Each request supplies physical_id, quantity, expected_quantity,
expected_remaining, its immutable receipt, and material_allocations; every
allocation retains material_row_id and quantity. The existing recipe's actual
raw ItemClass, blessing, enhancement, selected row/cost, restrictions, locks and
current date must agree. The canonical key is allowed only for the exact native
receipt, and its selected pool remains row-bounded; same-name older objects are
not silently consumed instead.

The existing quote/execute/quest-material join now stages native physical
remainder and used ledger alongside actual recipe inventory debit, quest uses
when present, output, fee, usage, log and existing RNG/save. Only selected IDs
are replaced; whole source candidates are not blindly merged. Failure policy
that retains all materials also retains these units. A same-key declared failure return now follows the exact retained-unit
transaction described below.

Current non-equipment crafting outputs require their actual typed supplier or
supported native physical-quantity owner before the final save. This stages
ownership once on the executor's already credited output without adding the
inventory result twice. Unsupported outputs hold the transaction instead of
creating name-only stock. Existing physical equipment/wallet outputs keep their
owners. No additional recipe, amount, probability, source UI or free reward is
created. Existing duplicate cached-only recipe_evidence implementation was
removed in favor of the already integrated cache-preserving original-reader
method; no test or parse run was performed.

## Exact failure refund and whole warehouse custody (later, unverified)

For an already selected original failure output of the same ItemClass, blessing,
zero enhancement and exact inventory key, the craft join retains the returned
quantity on the actual selected physical IDs in request order. Only the net
lost units reach physical debit/used_quantity. Gross source costs, allocations,
original output and retained-unit receipt proofs remain in the craft journal.
The output supplier subtracts this already-retained quantity before staging any
additional output, so returned old units do not acquire a new supplier origin.
The first-grant receipt/quantity/ID is unchanged, including a fully returned
selection. Fees, failure policy, usage, output probability and RNG stay with the
existing executor. Other output identities continue through their own suppliers.

`current523_native_stack.transfer_warehouse(world,name,quantity,direction,id)`
is called by the existing World warehouse request after its existing source/
expedition/lock restrictions. It supports an explicitly selected **whole current
remainder**, with no per-request limit below that remainder and the exact-integer
save limit (2^53-1). The
same unmodified physical ID/receipt/used count moves between carried and stored
instances; both count dictionaries and warehouse snapshot are saved together.
Source IsStorable, equipped state, locks and withdraw weight remain effective.
The save/load quantity guard now follows active and warehouse custody and
rejects duplicate IDs, unexplained removal or missing remaining units. Only the
exact transient warehouse candidate authorizes that custody move. A save error
blocks retry until load; no memory adoption occurs before confirmed save.
Partial bundle splitting remains explicitly held. Source floor custody now
follows the transaction described below;
this is an ownership hold, not a native no-drop/no-storage rule. No new tests,
parsing, game execution, rendering or CI were run.

## Existing floor lifecycle with typed custody (later implementation, unverified)

The existing one-item drop action now moves a selected native physical object
only when its actual remaining quantity is one. Larger bundles remain held for
an explicit split contract. Raw source IsDroppable, locks, equipped/life state,
existing placement radius/LOS and the real ground manager placement are retained.
`stage_spawn` prepares that existing ground record without a live grant; only
after the inventory/physical/floor candidate saves does `publish_spawn` attach
its existing view. No source image or UI is generated by this code.

Pickup validates the actual selected view, visible delay, range/LOS, weight,
unchanged record and unique physical ID. It saves floor removal plus the exact
same physical object and inventory increment before adopting either side. This
is relocation of an issued unit, never a new supplier receipt or new grant.
Save/load guards now follow carried, warehouse and physical floor custody,
reject duplicate IDs and unexplained removals. The actual World pickup route
uses this owner before source-NPC acquisition and the older generic route.

The existing ground lifetime remains the host rule, not a claimed native item
expiry. Its cleanup now saves a separate `discarded_quantity` and explicit
`TWILIGHT_existing_ground_lifetime` reason with the immutable original receipt;
`used_quantity` does not increase. Thus disposal cannot become item use or free
reacquisition. Protected typed records are not silently removed by generic map
clear/prune/restore. Restore retains an expired typed record until the ready
owner can commit its disposal; failure preserves it and blocks retry on an
uncertain save. The existing manager defers nested pruning during this write.

The physical ID/first grant/receipt/used count stay unchanged through supported
relocations. Actual original UI/image input and runtime observation remain
separate; all new code is unexecuted/unverified, with no new CI or pass count.

## Explicit partial partition ownership (subsequent implementation, unverified)

Partial warehouse requests (any quantity below the remainder) and the
existing one-unit floor action can now partition an actually selected native
bundle. The original parent's immutable schema1 receipt and first grant quantity
are unchanged. Its transferred quantity is separate from used/discarded/remaining
quantity. No source supplier stage_grant is called to manufacture the child.

A child gets a new physical ID and a `source_native_stack_receipt` **schema2
partition** receipt. Its granted_quantity is the allocated branch quantity,
not a new original grant. `origin.kind=owned_quantity_partition` retains the
exact parent ID and complete immutable parent receipt plus partition ID.
`proof_entry` exposes allocated_quantity separately and first_grant_receipt
returns the original root receipt unchanged. This namespace is distinct from
native_awakening_supply's own schema2 supplier record and schema4 catalog input.
The child's record/source/ItemClass/blessing/enhancement is copied unchanged.

The saved source_native_stack_partitions journal ties each parent/child receipt,
quantity and before/after remainder/transfer counters together. Parent transfer
chains, child existence or completed receipts, initial grant budgets and unique
custody are checked at the existing save/load boundary. Original partition rows
cannot be replaced; a new row is accepted only in that exact transient selected
warehouse/drop transaction. Partitioned units are not counted as used, discarded
or free new rewards. Subsequent use/refund/disposal retains their branch history.

Parent remainder, child target custody, both balance dictionaries and complete
partition/use state share one existing save. On failure no live partition is
adopted and uncertain writes block retry. Whole-remainder movement retains the
existing ID without a partition. No old name-only inventory, legacy quest reward
or prior source receipt is mass converted. These are implementation contracts,
not new source rules, source-file use counts, runtime evidence or verified passes.

## Source-reader native-use ABI

`current523_native_stack.use_owned_original(world, original_item:Dictionary,
request:Dictionary) -> Dictionary` accepts the **entire original ItemClass row**
separately from exactly five selected-ownership fields: physical_id, quantity=1,
expected_quantity, expected_remaining, source_native_stack_receipt. Pass the
actual opaque receipt from that physical object; do not reconstruct it from an
ID/name. The original row must equal the held current original and immutable
receipt row; expected remainder must be the actual selected current quantity
minus one. The receipt may be this owner's supplier schema1 or partition schema2.

This delegates to the existing typed quantity/effect/single-save transaction.
Success requires `ok && saved && consumed==1`; handled is recognition only.
Unknown effect owners return source_use_supported=false and preserve ownership.
It does not treat a raw quest-pending record as native ownership: the existing
quest_reward_ownership/quest_item_provider.try_use_held boundary remains separate,
and its handled boolean is not a successful-save result. These are existing
owner responsibilities, not a second source reader or a free native conversion.

The original ItemBookID -> preserved eqc collection/slot mapping and accepted
collection projection are not established by this native consumable interface.
No mapping from display identity or an undocumented ClassID is invented here.

## Original finite buff use and three restoration inputs (later, unverified)

ItemData's existing `typed_references[].buff_definition` graph now feeds the
published compiler's `_timed_buff_spec` mapping in the current native projection.
No new source loader is written: public271's Bonus reader at57641f76 supplies
required Unit and optional UIUnit references, while original BuffClass/Group/
BuffBonus rows arrive through its existing buff reader. The same public
compiler's flat stat names, positive duration, self-target/category constraints,
source group priority/overlap/lifecycle and unsupported action/state predicates
are retained. Unknown/conditional/extra positive effects keep the use blocked.
No probability or source time rule is inferred.

A supported source_timed_buff now follows the same selected physical debit/use
ledger as HP/MP. Its actual source-group replacement and typed fields go into
the existing active_item_buffs/timer/death/cancel/stat consumers. New buffs,
remaining quantity, cooldown, clamped HP/MP and unchanged private RNG share the
same sealed save; no live buff is applied before success. Original sprite IDs
only reach the existing emitter. The original record+opaque receipt use ABI
remains unchanged and now admits these supported finite effects.

Existing exact MP-regeneration376/385 and experience1186 reducers now require
`patch523_monster_drops.current_original_definition(record)` and the schema4
archive proof instead of the historical38ee final-input gate. Their full raw
ID/effect/value/group/lifecycle constraints remain. MP cadence is still the
existing configurable TWILIGHT clock (default30seconds), explicitly not a
verified native interval. The new pure regeneration contract does not assign a
clock during acquisition; actual use rechecks the real user's setting.
Unsupported infinite-food/context effects remain held.

The public271 original restoration reader supplies233/237/236 source values;
its exact selected raw input is compared to the native definition. Additional
237/236 native use requires the complete six-effect/unit/normal-blessing/1000ms
contract and matching original HP dice. It joins the existing HP modifiers and
quantity save, without consuming an old same-name legacy balance or adopting
JSON numeric fallback. No original table/file/item completion count or new
runtime pass is established by these unexecuted connections.

## Original ordinary-bag outputs and actual ownership (later, unverified)

The existing public271 RewardData reader at57641f76 supplies LuckyBagClass,
whole ordered LuckyBagEntityView/type/class-limit/raw-item relationships. The
native projection ports the published `_source_reward_bag_spec` contract. It
retains all source IsGiven/probability rows and mapped initial equipment levels,
root/entity class scope, Test/dummy holds and original quantities/blessings.
A weighted pool must retain the existing complete10,000,000 total for each
admitted original class. No missing positive candidate is dropped or normalized.
FinalReward/Selectable and other unknown entity semantics are not activated.
The existing1..10 local draw setting remains explicitly host policy, not a
newly asserted native count. This is unrelated to the separate shop1,000,000
GotCha/ticket namespace.

Actual native bag use preflights every eligible positive reward against the
real registered source supplier, then uses the existing selector on a private
RNG candidate. Unsupported/unregistered/expired/conditional child supply holds
the whole bag before a live RNG change or input debit. Exact current class
identity uses the existing saved class binding only when its full source Class
row matches the held current original. No source reader or probability engine
is duplicated, and nested child bags are granted, never automatically opened.

Selected input debit and immutable used/remainder receipt reach the shared
supplier as its **baseline state**. The supplier's full inventory/physical/gold
candidate therefore preserves that debit; it is not blindly merged over it.
Actual reward ownership, floor-independent bag acquisition, input/use journal,
source entity outcomes, RNG and cooldown save once under the exact transient
owner seal. Live ownership and RNG change only after success. The immutable
source_native_bag_uses journal preserves previous result/RNG receipts; failures
block retry until load when durable outcome may be uncertain.

For existing raw quest-held bags, the same use_owned_original interface now
accepts the same five-field request with `quest_reward_receipt` **instead of**
source_native_stack_receipt. It requires the exact common quest ownership/full
original ItemClass/remaining proof and source_use_immediately=false. The common
quest consumption ABI owns its debit/first-use fingerprint and quest_state;
actual native outputs use the same supplier transaction. No transient native
input, raw-key rename, old reward conversion, duplicate debit or name-only child
grant occurs. Quest item activation routes ordinary bags to this result API
before older scalar-only consumers. Other raw quest effects retain their
existing separate owners. Success still requires ok && saved && consumed==1.

Known display-only flags can use only the existing configurable presentation
policy at actual use; owning a supported definition is not permission to ignore
a disabled policy. Missing original selection UI and unsupported reward kinds,
child suppliers, variants or other effects remain explicit holds. No original
UI is created, no GachaCraft/ItemCraftRecommend/QuestFreePass meaning is inferred,
and no new run/test/render/CI or source-use percentage is established.


## Exact original selection and the same result owner (unexecuted)

The existing public compiler's simple SelectReward contract is now projected
from271's original Reward graph, without a second raw-table reader. It accepts
only exact root Reward111/SelectReward, one SelectMaxCount, eligible original
Class rows, and child Item rewards with known positive amount/blessing and
simple receipt/lifecycle flags. RewardEnhancementTypeID is not an initial
weapon enchant number. Other/nested/attribute reward semantics remain held.

Native supply can retain these unopened boxes as actual quantity-owned items.
The actual consumable and quest-held activation paths return a read-only
requires_original_selection proposal; they neither choose the first row nor
construct the previous authored replacement dialog for a current DTO. Actual
original UI nodes/pixels/event binding remain267's responsibility. A pending
proposal, cancellation or unavailable original UI does not debit any quantity.

The callable UI boundary is:

- consumable_service.quote_owned_original_selection(original_item, ownership)
- consumable_service.claim_owned_original_selection(original_item, ownership,
  entity_id)

original_item is the complete current ItemClass row. ownership has exactly
physical_id, quantity=1, expected_quantity, expected_remaining and exactly one
source_native_stack_receipt or quest_reward_receipt, as in use_owned_original.
entity_id is SelectRewardEntity.ID, never the output ItemClass ID or row index.
The proposal includes original source entity rows and eligible choices, opaque
ownership request and source selection ID; it is not an authorization token.
Claim re-reads the current original graph, full source/ownership/remaining,
class/level/service/time/life/lock/use/cooldown conditions and exactly one chosen
source entity. An unrelated item's quote cannot execute a different effect.
The old claim_selection result wrapper accepts this same ownership argument
for a current DTO; it refuses a name-only current-source request.

Only the actual selected source output goes through the existing registered
supplier. Unsupported positive output/variant/owner holds the input. The
supplier baseline already includes the actual selected debit; full candidates
are never blindly merged across independent states. The shared bag/selection
result owner stages output physical identity, input remaining/used receipt,
source selection/outcome journal, cooldown and quest state in one sealed save.
The private RNG is unchanged for an explicit choice. Save failure or uncertain
post-save adoption blocks retries until normal reload. Success requires
ok && saved && consumed==1, not handled or a quoted candidate.

If an equipment Reward has no source initial-enchant field, the original value
remains null in its supplier lineage/journal. The previously existing
patch523_select_reward_initial_zero_enabled option must authorize the labelled
TWILIGHT +0 default; it is never presented as original Reward data. Original
input receipt, selection ID/entity and output identity are separate provenance;
no historical selected rune/quest record is renamed, erased or regranted.

All these changes are code-only, unexecuted and unverified. Actual original
selection screen wiring, unsupported reward/effect owners, ItemBook/eqc and
polymorph-entity admission remain separate boundaries. The existing current DTO
already exposes source_weapon_type_id/name from the gameplay WeaponType row;
Sprite action enums must not be used as gameplay weapon identity.


## Actual native ammunition custody and combat cost (unexecuted)

The already-existing patch523_ammo consumer's exact original Arrow/Bullet/Sting
small/large damage and sprite fields now admit native quantity-owned supply.
Current-source admission checks the complete current DTO/raw row and every
unconditional typed bonus/unit; unknown effects/conditions keep the reward held.
This feeds the shared supplier/drop/craft/bag output owner; it does not generate
ammunition or convert earlier same-name shop/legacy/raw quest stacks.

Existing inventory activation passes its selected physical ID to equip_ammo.
With multiple actual stacks an unspecified ID cannot select an arbitrary one.
The equipped name and immutable physical ID/receipt are saved together in
source_native_ammo_equipped. There is no automatic substitution of another
native stack or name-only legacy balance. A worn whole object cannot silently
move to the warehouse/floor; a partial partition keeps the selected parent's
original receipt. An exact spent last-unit pointer is inactive during pure
staging; the confirmed ammo transaction clears it and preserves the use ledger.

Existing normal attack launch calls consume_ammo with the real target and its
existing cost of one. Existing skill spending passes its established
ammo_per_hit × hits and MP cost. Selected actual quantity, used/remainder
receipt, optional MP cost, equipment clear on exhaustion and immutable
source_native_ammo_uses journal share one save. Saving failure leaves live
quantity/MP/equipment untouched and locks uncertain retries until load. The
result requires ok && saved && consumed==requested quantity. Unsupported raw
quest-ammunition ownership is still separate; it is not relabelled native.

The prior configurable uniform/maximum/disabled ammo damage interpretation is
retained as host policy, not recovered native odds. A new quantity-owned
ammunition stream is explicitly isolated as
TWILIGHT_source_native_ammo_independent_v1: its initial seed derives from the
existing world seed and a fixed domain string; its saved state/outcome joins
the ammo transaction. Ordinary combat/draw RNG is not advanced by that debit.
The queued existing attack receives the committed ammo bonus so the final shot
cannot lose its profile after the stack is exhausted. Hit resolution/target
life remains with the existing combat callback; this is not a claim that all
combat state is one persisted transaction. Skills receive no invented extra
ammunition damage formula. Existing projectiles/visual actors remain unchanged.

Public271's57641f76 source523_ammo reader also replaces the old shop numeric
JSON input: eleven reviewed IDs retain the existing shop source/name namespace
and host material/undead policy while values come from the common original.
It is distinct from native physical ownership; no old shop balance is silently
converted into a new native UID.

## Adopted large-source numeric inputs (unexecuted)

The public271664919da input adapters are joined narrowly, preserving this
branch's world/item/NPC ownership work. The current source ItemClass.Weight
reaches the existing item_weight_index and carry/transaction checks. Original
raw units stay untouched; ceil(raw ×3/351) is an explicitly configurable
TWILIGHT estimate calibrated to the existing item233 host weight, not an
original unit fact. Source zero stays zero; legacy weight policy stays separate.
A bad applicable estimate retains the previous complete index.

Exact already-admitted NpcClass Fire/Water/Earth/AirResistance reaches the
existing elemental-resistance/damage reducer. Its1.0 scale is explicitly a
configurable estimate with the original numbers and source/policy proof retained.
Other channels, spawn, ID/Sprite/DescId, original actor rows and source eligibility
are preserved; no AI, target identity or probability is invented. Neither input
adapter supplies a dialogue-to-mobile-NpcClass relationship. The current dialogue
service's textual npc_id is not interchangeable with an admitted actor's
source_m_npc_id; no name/Sprite/legacy-ID portrait mapping is introduced.

All later code remains unexecuted/unverified. No new tests, parsing, game run,
render or CI, percentage, natural encounter rate or original-image/UI completion
is asserted. Unsupported ItemBook/eqc, GachaCraft output namespace, recipe
recommendation semantics and current polymorph-entity admission remain explicit.


## Raw quest ammunition through the existing quest owner (unexecuted)

The existing held quest activation now recognizes only the exact currently
supported ammunition definition and passes its actual raw physical ID to the
equip owner. ammo_owned(world, physical_id) is a consumer view: for raw quest
ownership it requires common OWN.proof, immutable whole current ItemClass,
source ZIP identity, original blessing and source_use_immediately=false. It
returns the canonical effect definition separately from the original inventory
key/physical object/quest receipt. The saved raw record is never renamed or
registered as a new native grant, and original granted quantity stays immutable.

ammo_record(world, inventory_key) exposes that definition only for the currently
selected proven raw instance. Existing WeaponType ammunition-category/family,
skill-arrow and worn checks receive this view; equipped_ammo remains the actual
raw inventory key. source_native_ammo_equipped adds ownership_kind=quest only
for this exact proof branch. Native three-field selections retain their format.
An invalid current selection is handled as a failure, so the old name-count
skill/shot fallback cannot debit an unproved raw or native balance.

Actual quest ammo debit delegates once to QUEST_CONSUME.stage, preserving its
first consumer fingerprint, source_reward_quantity and item_grants.used_quantity.
The same final payload includes quest_state, inventory, actual raw instances,
MP where needed, selection/exhaustion and ammo outcome/RNG state. It must pass
QUEST_CONSUME.matches_payload before the sealed save. The quest state is adopted
only after confirmed save; uncertain adoption blocks retry until normal reload.
The existing common quest ancestry/receipt/save owner remains authoritative;
no parallel quest quantity ledger or fake native origin is introduced.

This closes a code-only ownership bridge, not a new runtime pass or all-quest
completion claim. Natural quest issuance/launch/restart has not been rerun.
Original UI binding and the other listed unsupported meanings remain pending.


UI2673b9821b1 supplies hud.bind_original_npc_dialogue_portrait(context_provider,
image_provider). The current dialogue_service.resolve(npc_id,node_id,state)
returns textual npc_id/node_id and dialogue fields; source_registry is the
existing L1J registry. The admitted actor path exposes source_m_npc_id only for
that separate actor. Neither existing result supplies an authoritative relation
between these namespaces. Consequently269 has no ok:true portrait context to
register; the required context remains unavailable for that exact relationship.
UI/image implementations are not copied or fed a legacy/name/Sprite guess.
Source portrait pixels, v14 installation and actual display remain their owners'
separate boundaries. This information does not block the actual item consumers.


## Current original books to the existing learning owner (unexecuted)

Original ItemData BuffCardID→deck41 Spell→SpellClass/SpellLearnLimit now projects
the public _source_skill_book_spec subset into the current native DTO. Exact
self-use/category/deck, one card reference, quantities/flags, ordinary class/
level/zero unresolved prerequisite rows, Test/dummy and server/date holds remain.
No new learning prerequisite or cast formula is inferred. The existing public
player_skills523 canonical row formatter and actual public binding digest select
the original row JSON/SHA, rather than introducing another raw spell reader.

Actual selected native use now joins one quantity debit with catalog.export_state
learning and source_skill_book_receipts through the existing save owner. Raw
quest books use the same five-field use_owned_original entrypoint and common
QUEST_CONSUME.stage/matches_payload; source_reward_quantity, original grant and
item_grants.used_quantity stay with their original owner. The held quest item
caller routes these exact source definitions before its older reviewed subset.
No transient native input, book-name alias, old grant conversion or regrant.

Learning requires the actual installed player_skills523 adapter: either the
existing original_bound_profiles mode with full source identity or the exact
already reviewed441-profile skill input256f0ba0, plus the fixed public binding
497a594e and one exact SpellClass/row JSON/SHA match to a real registered skill.
A read-only source reference by itself cannot learn or enable a missing spell.
The existing catalog handles class/level/prerequisite/already-learned/runtime
restrictions. The four explicitly reviewed reference-book identities may reuse
the existing learning-only record; their casting/AUTO/quickslot block remains.
New source-native learning cites its actual item_definition_archive and never
pretends that the old item BIN was the current input. Historical receipts and
legacy namespace fields remain untouched. Missing spell-group/cast ownership
is retained as an execution dependency, not newly labelled a SpellLearnLimit.

The complete candidate contains original_skill_state, selected real instance/
inventory remainder, used receipt, cooldown and consumable learning receipt,
plus quest_state when applicable. Only after confirmed save does the existing
catalog adopt its staged learned/knowledge map and refresh its own passive/buff
consumers. Save/adoption uncertainty blocks retries until normal reload. Actual
learning is separate from whether an existing spell engine can execute it;
unsupported references, group/card/polymorph/date/server conditions remain held.

This is implementation-only: no new books/skills were counted as verified, no
441-skill completion assertion, no test/game/parse/render/CI or pack rebuild.
The existing source reader and skill engine are reused, not copied/replaced.


## Original skill-service costs and latest source inputs (unexecuted)

The actual original skill_service.material_plan/spend path now receives the
same physical ammunition owner, separately from the earlier World synthetic
skill-cost path. Its existing arrow/bullet cost keys identify host cost roles,
not replacement ItemClass identities. The selected original gameplay category,
real physical ID/receipt/current remaining and equipped proof must match.
Existing MP, HP and additional legacy-material costs join the already-paid ammo
candidate before the single save. They are never merged from an unrelated full
inventory, and a protected physical material cannot fall through to name-only
legacy subtraction. A refused/uncertain spend prevents the existing effect/
queued progression action; no cast engine or cost/probability is introduced.

The existing public skill bindings' explicit SpellMaterialType→native_item_id
and inventory_key contract also reaches actual native or raw quest-held
materials. spell_material_profile preserves original89/type identity, exact
public binding SHA, current whole item/archive, normal blessing and source
conditions. This is custody/material-consumption support, not a claim that its
other positive item effects execute. Currency wallets remain with their
separate owner; they are not renamed into quantity stacks.

plan_spell_material(world,skill,cost_key,quantity) uses only the already accepted
source523 binding and its existing _source_materials proof. Existing usable
legacy aliases retain their original priority. A missing remainder may quote
only exact normal-blessing native/quest physical objects of the explicitly
bound ItemClass, with eligibility/locks and immutable receipt. Selection uses
labelled TWILIGHT deterministic physical-ID order solely for these custody
units, not native odds/amount or an ID alias. Every chosen object and expected
remaining is recorded as a five-field request; commitment consumes those exact
objects, without substituting a different legacy object or miscrediting a
quest receipt. Other explicit crafting/equipment material selections retain
their own original contracts and are not replaced by this ordering.

stage_owned_debits(world,requests) stages native and common-quest debits, joins
only their selected physical edits and arithmetic decrements against one base,
and retains native ledger plus quest_state. Two full candidates are never
blindly merged. spend_original_skill_materials saves that selected quantity,
MP/HP/remaining, common item_grants.used_quantity, first receipt fingerprint
and immutable source_native_skill_material_uses together. With ammo, the same
material requests are included by consume_ammo in its single transaction.
Current quest payload proof is checked before save and quest state adoption
waits for confirmed success. Save/adoption uncertainty blocks retries. No
transient live item, raw-key rename, native regrant, new material spelling or
full replacement of the skill/loot/crafting engine occurs.

Narrow Data271e75ddb9a inputs are now adopted rather than duplicating readers:
new-learning class/level/ordinary-condition checks keep historical owned/cast
levels on the old host path; direct permitted spell distance/element fields
reach existing targeting/damage consumers; the already selected reviewed child
spells keep their current physical result while reading their original element.
Uniform positive Range across every already admitted attack of the exact same
NPC reaches existing actor attack_range/current_attack_range. Mixed/unknown
ranges remain held for a consistent selected-attack planning receiver; no max/
min, new AI or attack choice is inferred. LuckyBag's declared exclusions now
come from the latest shared reader, without removing/renormalizing a pool.
Distance32/48 and uniform-NPC range58 are independent labelled adjustable
TWILIGHT estimates, not recovered source grid/geometry or calibration facts.
Original weapon-relative and positive minimum-cast-range context stays raw.

Remaining exact input/owner boundaries include ItemBook→eqc identity and accepted
slot projection; current original polymorph entity paired with the existing
source_weapon_type_id gameplay property; ItemCraftRecommend comparison/history/
custody/Priority; GachaCraft output ClassID/candidate admission; QuestFreePass
and nested/FinalReward/other unconfirmed reward execution. Display/acquisition
flags never grant ownership or override source NoMerge/Test/date restrictions.
UI267/image270's NpcImages.bind_dialogue(hud,context_provider) requires the still
absent authoritative dialogue→mobile NpcClass relation; it is not registered
with a fabricated positive ID. Actual original UI/image installation and display
remain separate. All latest paths are unexecuted/unverified, historical58/146
and88 remaining are unchanged, and no95% use assertion or new checks are made.


Before original skill-cost commitment the owner re-reads that actual existing
service's material plan and requires the exact physical requests, legacy costs,
MP/HP and primary ammo quote to still match. The transient resolved skill is
not adopted as a new definition; only its quote digest is retained in the ammo
outcome journal. This is another runtime transaction guard in source code, not
an executed verification of the latest implementation.


## Current native310 and source visual handoff (unexecuted)

The existing exact Item310→Buff27→Player.clear_poison owner now accepts the
current full original definition instead of requiring the old final item BIN.
Its three exact item bonuses, group/priority/instant-kind proof, source-use
conditions and existing transient poison policy stay. The native quantity
branch requires the selected real UID/immutable receipt, uses Stock.stage_debit
once and retains that updated consumable ledger when appending the existing
cure-use record. Raw quest debit remains the common consumption owner. Existing
first-use historical pack fingerprints stay; new records cite the actual
original item archive and never pretend to consume the historical BIN.

The same existing cure owner stages quantity/cooldown/use journal, confirms the
save and adopts quest state successfully before clearing only Player's existing
poison. A current typed stack cannot fall back to name-only legacy subtraction.
Failed or uncertain adoption preserves/restricts retry as before. This enables
shared native supply/activation for the exact supported310 effect, without
changing other poison/curse/status namespaces or inventing a duration-zero buff.
No game/test/parse/render/CI has been run for these edits.

Confirmed direct native HP/MP/buff and bag/selection results now include
source_use_context: full original_item, source_definition_archive, selected
physical_id/remaining, original effect_sprite_id, commit_key and existing
visual_dispatch_owner/visual_dispatch_attempted. The cure owner returns the
same original row/192/selected-ID context. This is a **post-save data handoff**,
not a second event to emit. A true dispatch_attempted means the existing call
site was called; render_observed=false means no render observation is supplied.
Failures/pending selection have no committed-effect context. Actual pixels and
which received source bank can display an effect remain the Sprite owner.
Effect16007 is not synthesized or treated as installed here. Sprite follow-up
8b5b67e8 is unpublished and was neither imported nor copied. Its later official
integration must patch the existing one emission call to the agreed full-row
API, preserving these newer cure prepare/commit changes; it must not overlay
an older whole cure file or replay a result already dispatched.

## Exact current floor context for Sprite ownership (read-only, unexecuted)

Existing field/API handoff:

- world.ground_loot.records[ground_id] / views[ground_id] are the actually
  published current-floor selection/view, keyed by record.id and current map.
- floor record.item_record is the existing source DTO snapshot when present;
  a player native drop also has physical_item.id and physical_item.data with
  the actual immutable physical receipt/remaining. Enemy floor selection may
  not have a carried physical UID until the existing acquisition owner runs.
- ItemClass is preserved as item_record.source_original_item; Sprite IDs are
  source data, not IconID. No Sprite/SpriteID field rename or icon substitution
  is performed by the item owner.
- world.ground_loot.source_item_context(ground_id) returns that full original
  row and actual floor/physical selection only if the existing current source
  definition and complete raw row agree. It includes source_basis and archive,
  but ownership_authorized=false, sprite_action_selected=false and no render
  observation. Missing/legacy/unproved source returns an unavailable reason.

The existing stage_spawn/publish_spawn, quantity, pickup, transfer, physical
receipt, lifetime and save code are unchanged by this floor read-only method.
It selects no animation/action/frame and supplies no texture or new image. The
Sprite owner can consume the exact original row and actual floor view through
its separate actor bank API when published. UI icons remain a separate role.


## Original Sprite field correction and latest source readers (unexecuted)

The native item DTO now reads the declared ItemClass.SpriteID and preserves
SpriteAnimationID separately. The former Sprite field belongs to other source
schemas and was the wrong item field. No original row is renamed or modified;
source_sprite_id is derived metadata, not an AssetView ID, effect ID or IconID.
Existing physical receipts keep their original raw row; there is no mass
migration or new Sprite/member/frame/image. The readonly floor context also
returns ground_record, the exact current floor snapshot (including life/map/
selection data), without changing its save/quantity/ownership behavior.

Data271559efd1d's current spell-group source reader and accepted-bound-ID
adapter are adopted narrowly. Existing explicit native-ID and VERIFIED legacy
claim priority/numeric bounds are preserved; an explicit invalid/null claim
cannot be bypassed with a bound fallback. Only a registered canonical skill,
actual accepted profile/public binding/root SHA/current whole original spell
and held same-archive group model may supply an otherwise absent ID. Existing
allows/owns_source consume it for membership/mastery/prerequisites. Existing
choice, conversion cost/counters/replacement/state/save code remains. Source
input can reuse the already supplied common ZIP only when the unoverridden
default is absent, never after explicit/bad-SHA/read/permission failure. New
source Test/dummy payment rows are not admitted; historical storage is retained.

The same public checkpoint's named NpcSpecialResistance Stun/Hold/Fear values
feed the existing actor stun_resistance/hold_resistance/fear_resistance readers.
The exact admitted NPC, original complete owned rows/type rows and source pin
are required. The scale is 0.0001 (1,000,000 = 100%) since 2026-12-24. Duplicate,
unknown/excluded and invalid values retain prior input; from 100% on the status
is an immunity (user decision 2026-12-24). Existing status rolls/AI/effects,
actor identity, ownership and saves are unchanged.

Image270's published9fc7c6aa ground handoff confirms ItemClass.SpriteID is a
Sprite domain; ItemClass has no declared base-ground Texture2D AssetID.
UIItemDropEffect is an effect role and cannot substitute the base item. The
Sprite owner now has ground_loot.source_item_context(id) plus actual
views[id] to consume the original declaration and selection without a second
item owner. Its action/member/render contract is still separate.

The same image checkpoint's dungeon caller requires an actual selected
PartyDungeon row→PartyDungeonTypeID or selected CompetitionDungeon.ID and an
explicit entrance/popup target. Existing tower/orim/special/recharger stage/
row/item IDs do not establish that relation. Current entry models supply no
authoritative foreign-key/source_basis for it, so269 does not fabricate a
positive context, name/number alias or substitute UI target. Data271 owns that
original input relation; UI267 owns its authored node and270 its asset lookup.
Image follow-up is paused; no replacement image lane is started here. These
external input/role boundaries do not stop the actual item consumers above.

All these later edits remain unexecuted/unverified. No new test, parse, game,
render, source-byte audit, CI, pack generation/upload or measured-use count.


### Existing special entrance input clarification

The absent Party/Competition bridge above is specific to those two source
relations. It does not mean every dungeon entrance image lacks a current
selection. Data27177b7e4ec identifies the already exposed actual special entry:
world.source_dungeon_entries("special",false)[selected_index].row.EntranceAssetID.
That exact existing selected row supplies the direct entrance asset role; it
needs no invented PartyDungeon/CompetitionDungeon foreign key. HelpBoxAssetID
remains another role. UI267 still supplies the authoritative original entrance
target, and the already published/merged270 resolver supplies that actual asset.
No duplicate wrapper/reader, new UI/image lane, first-entry selection, special
entry activation or ownership/save change is added merely to forward this
already exposed field. Existing tower/orim/recharger IDs do not become mobile
Party/Competition identities. These display/input boundaries remain distinct
from the existing dungeon execution and saved entitlement owner.
