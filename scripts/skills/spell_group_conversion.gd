extends RefCounted
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## Source facts remain private. Counter/payment execution is explicit TWILIGHT policy.
const SOURCE_SHA='d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832'
const CommonSource=preload('res://scripts/resources/current523_definition_rows.gd')
const DEFAULT_SOURCE='user://sources/lineagem_patch523_all_content_validated_and_508_520_deltas.zip'
const CLASS_IDS={'요정':2,'마법사':3,'투사':5,'총사':34}
const ELEMENTS={'Elemental_Fire':'fire','Elemental_Earth':'earth','Elemental_Water':'water','Elemental_Wind':'wind'}
var world:Node
var settings:Array=[]
var costs:Array=[]
var replacements:Array=[]
var groups:Dictionary={}
var labels:Dictionary={}
var members:Dictionary={}
var items:Dictionary={}
# Input provenance is separate from the character/class save in state.
var source_input_identity:Dictionary={}
var source_row_metadata:Dictionary={}
var _bound_memo:Dictionary={}
## canonical skill ID -> [locked profile, locked binding, locked member row or
## null, adapter, its revision, source generation] that passed every check.
var _locked_accepts:Dictionary={}
var _bound_adapter_id:int=0
var _bound_revision:int=-1
var _bound_generation:int=-1
var excluded_input_items:Dictionary={}
var excluded_input_item_reasons:Dictionary={}
var _input_read_problem:String=''
var state:Dictionary={'schema':1,'source_snapshot':'patch523','classes':{}}
var problem:String=''
var save_blocked:bool=false
var busy:bool=false
# TWILIGHT: counters belong to this character/class; choose one listed payment.
# Source defines counts 1 through 50 only. No extrapolation or free missing costs.
var policy:Dictionary={'payment_mode':'alternatives','max_defined_count':50,'allow_test_materials':false}
func configure(owner:Node)->void:
 world=owner
 problem=''
 _input_read_problem=''
 var input:Dictionary=_source_input()
 if input.is_empty():return
 var path:String=str(input.path)
 if FileAccess.get_sha256(path)!=SOURCE_SHA:problem='계열 변환 원본 ZIP SHA가 고정된 523 원문과 다릅니다. 입력 선택: '+str(input.selection);return
 var zip:=ZIPReader.new()
 if zip.open(path)!=OK:problem='계열 변환 523 원본 ZIP을 열 수 없습니다. 입력 선택: '+str(input.selection);return
 var parsed:Dictionary=_parse_source_input(zip)
 if parsed.is_empty():zip.close();return
 var config_path:String=''
 for arg:String in OS.get_cmdline_user_args():
  if arg.begins_with('--spell-group-policy='):config_path=arg.trim_prefix('--spell-group-policy=')
 if not config_path.is_empty():
  var parser:=JSON.new()
  if not FileAccess.file_exists(config_path) or parser.parse(FileAccess.get_file_as_string(config_path))!=OK:
   problem='TWILIGHT 전환 정책 파일을 확인할 수 없습니다.'
  else:
   var config:Variant=parser.data
   if not config is Dictionary or not config.get('allow_test_materials',false) is bool or config.get('payment_mode','alternatives') not in ['alternatives','adena_only']:
    problem='TWILIGHT 전환 정책 형식이 잘못되었습니다.'
   else:
    policy.allow_test_materials=config.get('allow_test_materials',false)
    policy.payment_mode=config.get('payment_mode','alternatives')
 zip.close()
 if not problem.is_empty():return
 # Publish only a complete source read. A failed reconfiguration leaves the
 # previous registries and saved class state intact, with problem blocking quote.
 settings=parsed.settings;costs=parsed.costs;replacements=parsed.replacements
 groups=parsed.groups;labels=parsed.labels;members=parsed.members;_lock_members();items=parsed.items
 excluded_input_items=parsed.excluded_input_items
 excluded_input_item_reasons=parsed.excluded_input_item_reasons
 source_row_metadata=parsed.row_metadata
 source_input_identity={'kind':'twilight.spell-group.current523.input.v1','source_snapshot':'patch523','archive_sha256':SOURCE_SHA,'source_sha256':SOURCE_SHA,'selection':str(input.selection)}

func _source_input()->Dictionary:
 var explicit:bool=OS.has_environment('TWILIGHT_SPELL_GROUP_SOURCE')
 var path:String=OS.get_environment('TWILIGHT_SPELL_GROUP_SOURCE') if explicit else DEFAULT_SOURCE
 var selection:String='explicit_environment' if explicit else 'default_archive'
 for arg:String in OS.get_cmdline_user_args():
  if arg=='--spell-group-source' or arg.begins_with('--spell-group-source='):
   explicit=true
   selection='explicit_argument'
   path='' if arg=='--spell-group-source' else arg.trim_prefix('--spell-group-source=')
 if explicit and path.is_empty():
  problem='계열 변환 원본 경로를 빈 값으로 명시했습니다. 입력 선택: '+selection
  return {}
 var file:=FileAccess.open(path,FileAccess.READ)
 if file==null:
  var open_error:Error=FileAccess.get_open_error()
  if explicit or open_error!=ERR_FILE_NOT_FOUND:
   problem='계열 변환 원본 경로를 읽을 수 없습니다. 입력 선택: '+selection+' · '+error_string(open_error)
   return {}
  # Only the absent, unoverridden default may use the already supplied archive.
  # An explicit path, permission error, bad SHA or parse error is authoritative.
  path=CommonSource.archive_path()
  if path.is_empty():
   problem='계열 변환 기본 ZIP이 없고 보유 원본523 입력도 연결되지 않았습니다. '+CommonSource.problem()
   return {}
  selection='held_current523_archive'
 else:file.close()
 return {'path':path,'selection':selection}

func _parse_source_input(zip:ZIPReader)->Dictionary:
 var next_settings:Array=rows(zip,'GameClassSpellGroup')
 var next_costs:Array=rows(zip,'GameClassSpellGroupCostView')
 var next_replacements:Array=rows(zip,'GameClassSpellGroupChangeSpell')
 var next_groups:Dictionary={}
 var next_labels:Dictionary={}
 var next_members:Dictionary={}
 var selected_items:Dictionary={}
 var next_items:Dictionary={}
 var excluded:Dictionary={}
 var excluded_reasons:Dictionary={}
 for row:Dictionary in rows(zip,'SpellGroup'):next_groups[int(row.ID)]=row
 if not _input_read_problem.is_empty():problem=_input_read_problem;return {}
 var wanted:Dictionary={}
 for setting:Dictionary in next_settings:
  if not next_groups.has(int(setting.SpellGroupID)):
   problem='원본 계열의 SpellGroup 참조가 없습니다: '+str(setting.SpellGroupID)
   return {}
  wanted[int(next_groups[int(setting.SpellGroupID)].DescID)]=int(setting.SpellGroupID)
 # The common reader holds these same pinned bytes; its large tables are
 # filtered there (same rows, same order) instead of parsed whole again.
 var shared:bool=CommonSource.identity().get('source_sha256')==SOURCE_SHA
 var group_ids:Dictionary={}
 for setting:Dictionary in next_settings:group_ids[int(setting.SpellGroupID)]=true
 for row:Dictionary in (CommonSource.rows_matching('DescData_Korean','ID',wanted) if shared else rows(zip,'DescData_Korean')):
  if wanted.has(int(row.ID)):next_labels[wanted[int(row.ID)]]=str(row.Description)
 # These are original membership facts, not skill registration or acquisition.
 for row:Dictionary in (CommonSource.rows_matching('SpellClass','SpellGroupID',group_ids) if shared else rows(zip,'SpellClass')):
  if next_settings.any(func(s:Dictionary)->bool:return int(s.SpellGroupID)==int(row.SpellGroupID)):next_members[int(row.ID)]=row
 for row:Dictionary in (CommonSource.rows_matching('ItemClass','ID',{26:true,1122:true,32801:true}) if shared else rows(zip,'ItemClass')):
  var id:int=int(row.ID)
  if id not in [26,1122,32801]:continue
  selected_items[id]=row
  var evidence:Dictionary=CommonSource.declared_exclusion('ItemClass',row)
  if row.get('TestItem')==true or not evidence.is_empty():
   excluded[id]=row
   excluded_reasons[id]={'test_item':row.get('TestItem')==true,'declared_exclusion':evidence}
  else:next_items[id]=row
 if not _input_read_problem.is_empty():problem=_input_read_problem;return {}
 if next_settings.size()!=16 or next_costs.size()!=1200 or next_members.size()!=193 or next_replacements.size()!=4:
  problem='523 계열 원문 행 수가 기존 입력 계약과 다릅니다: settings=%d, costs=%d, members=%d, replacements=%d' % [next_settings.size(),next_costs.size(),next_members.size(),next_replacements.size()]
  return {}
 return {'settings':next_settings,'costs':next_costs,'replacements':next_replacements,'groups':next_groups,'labels':next_labels,'members':next_members,'items':next_items,'excluded_input_items':excluded,'excluded_input_item_reasons':excluded_reasons,'row_metadata':{'GameClassSpellGroup':{'row_count':next_settings.size()},'GameClassSpellGroupCostView':{'row_count':next_costs.size()},'GameClassSpellGroupChangeSpell':{'row_count':next_replacements.size()},'SpellClass':{'selected_row_count':next_members.size(),'role':'group_membership_read_only'},'ItemClass':{'selected_row_count':selected_items.size()}}}

func rows(zip:ZIPReader,name:String)->Array:
 var member:String='content/'+name+'.json'
 if not zip.file_exists(member):_input_read_problem='계열 변환 원문 표가 없습니다: '+name;return []
 var parser:=JSON.new()
 if parser.parse(zip.read_file(member).get_string_from_utf8().trim_prefix('\ufeff'))!=OK:_input_read_problem='계열 변환 원문 JSON을 읽을 수 없습니다: '+name;return []
 if not parser.data is Dictionary or not parser.data.get('rows') is Array:_input_read_problem='계열 변환 원문 행 구조가 다릅니다: '+name;return []
 for row:Variant in parser.data.rows:
  if not row is Dictionary:_input_read_problem='계열 변환 원문 행이 객체가 아닙니다: '+name;return []
 return parser.data.rows
func _lock_members()->void:
 # Own copies: the common reader keeps handing out its rows to others.
 for id:int in members:
  var row:Dictionary=members[id].duplicate(true)
  row.make_read_only()
  members[id]=row
## Lock the profiles whose group rule allows() verifies, once their owner has
## finished sharing values (skill_service tick). From then on they cannot
## change in place, so one complete check is enough. False when all are done.
var _lock_key:Array=[]
var _lock_pending:Array=[]
const LOCK_BUDGET_USEC:int=1000
func lock_profiles_step(adapter:Object,budget_usec:int=LOCK_BUDGET_USEC)->bool:
 var key:Array=[adapter.get_instance_id(),adapter.get('revision'),members.size()]
 if key!=_lock_key:
  _lock_key=key
  _lock_pending=[]
  var skills:Variant=adapter.get('bindings').get('skills',{}) if adapter.get('bindings') is Dictionary else {}
  if skills is Dictionary:
   for id:Variant in skills:
    if skills[id] is Dictionary and members.has(_source_id_value(skills[id].get('spell_id'))):_lock_pending.append(id)
 if _lock_pending.is_empty():return false
 var started:int=Time.get_ticks_usec()
 while not _lock_pending.is_empty() and Time.get_ticks_usec()-started<budget_usec:
  var id:Variant=_lock_pending.pop_back()
  _lock_values(adapter.get('profiles').get(id))
  _lock_values(adapter.get('bindings').skills.get(id))
 return not _lock_pending.is_empty()

static func _lock_values(value:Variant)->void:
 if value is Dictionary:
  if value.is_read_only():return
  for child:Variant in value.values():
   if child is Dictionary or child is Array:_lock_values(child)
  value.make_read_only()
 elif value is Array:
  if value.is_read_only():return
  for child:Variant in value:
   if child is Dictionary or child is Array:_lock_values(child)
  value.make_read_only()

func export_state()->Dictionary:return state.duplicate(true)
func validate(value:Variant)->String:
 if not value is Dictionary or not (value.get('schema') is int or value.get('schema') is float) or value.get('schema')!=1 or value.get('source_snapshot')!='patch523' or not value.get('classes') is Dictionary:return '계열 전환 저장 형식이 손상되었습니다.'
 for key:Variant in value.classes:
  if not CLASS_IDS.has(key) or not value.classes[key] is Dictionary:return '계열 전환 직업 저장이 손상되었습니다.'
  var row:Dictionary=value.classes[key]
  for field:String in ['group','count']:
   var v:Variant=row.get(field)
   if not (v is int or v is float) or not is_finite(float(v)) or float(v)!=floorf(float(v)) or float(v)<0 or float(v)>1000000000:return '계열 전환 숫자 저장이 손상되었습니다.'
  if int(row.count)>int(policy.max_defined_count):return '정의되지 않은 전환 회차입니다.'
  if not settings.is_empty() and not settings.any(func(s:Dictionary)->bool:return int(s.GameClassID)==int(CLASS_IDS[key]) and int(s.SpellGroupID)==int(row.group)):return '직업과 계열 저장이 일치하지 않습니다.'
 return ''
func restore(value:Dictionary)->void:
 var error:String=validate(value)
 if not error.is_empty():save_blocked=true;return
 state=value.duplicate(true);save_blocked=false
 if world!=null and world.original_skills!=null:
  world.original_skills.catalog.stat_signature='';world.original_skills.catalog.resolved_signature=''
func current_group()->int:
 var job:String=world.job_class
 if state.classes.has(job):return int(state.classes[job].group)
 if job=='요정':
  var school:String=world.original_skills.catalog.schools.get(job,'water')
  for id:int in groups:
   if ELEMENTS.get(str(groups[id].Name),'')==school:return id
 return 0
## Every group in force. 드래곤 마스터리(임팩트) 67051 (DualMasterSpellGroup): "두
## 가지 각성 효과 선택 가능". The second one is the extra save field 'second' of
## the class row: absent it means none, a reader without it ignores it, and it
## rests while 임팩트 is not owned. A value that is no other group of the class
## is no choice either, never a damaged save.
const DUAL_CHOICE:Dictionary={'투사':67051}
func current_groups()->Array[int]:
 var result:Array[int]=[current_group()]
 var second:int=_second(state.classes.get(str(world.job_class),{}))
 if second!=0 and second!=result[0] and owns_dual():result.append(second)
 return result
func owns_dual()->bool:return _learned_of(DUAL_CHOICE)
func _second(row:Dictionary)->int:
 var second:int=_source_id_value(row.get('second'))
 var class_id:int=int(CLASS_IDS.get(str(world.job_class),-1))
 return second if settings.any(func(entry:Dictionary)->bool:return int(entry.GameClassID)==class_id and int(entry.SpellGroupID)==second) else 0
## The choice `group` would push out, 0 when none.
func pushed_out()->int:
 if not owns_dual():return current_group()
 var chosen:Array[int]=current_groups()
 return chosen[0] if chosen.size()==2 else 0
## The class row after choosing `group`: with 임팩트 it stands beside the last
## choice and the older one gives way (추정: no row tells which); without it, it
## replaces the first and a resting second stays.
func _chosen_row(job:String,group:int,count:int)->Dictionary:
 var row:Dictionary=state.classes.get(job,{}).duplicate(true)
 var first:int=current_group()
 if owns_dual() and first!=0:
  row['group']=current_groups()[-1];row['second']=group
 else:
  row['group']=group
  if _second(row)==group:row.erase('second')
 row['count']=count
 return row
func source_id(record:Dictionary)->int:
 return _resolve_source_id(record,false)

func _resolve_source_id(record:Dictionary,mastery_only:bool)->int:
 # Exact adapter only. Hashed historical IDs and names never become source IDs.
 var explicit:Dictionary=_explicit_source_claim(record)
 if explicit.present:return _source_id_value(explicit.value)
 var known:int=_known_bound_source_id(record,mastery_only)
 return known if known>=0 else _accepted_bound_source_id(record,mastery_only)

## The last answer for a catalog record while everything it was read from is the
## same: each owner and row is the same object, and what is not read-only is
## compared. A hit asks this for every worn buff. An id without mastery is known
## for allows() only, from the few values that answer reads.
var _known_bound:Dictionary={} # record id -> what _remember_bound keeps
var bound_checks:int=0 # complete checks (test counter)
func _known_bound_source_id(record:Dictionary,mastery_only:bool)->int:
 var known:Variant=_known_bound.get(record.get('id'))
 if not known is Dictionary or (known.mastery_only and not mastery_only) or not is_same(record,known.record) or not is_instance_valid(world):return -1
 var service:Variant=world.get('original_skills')
 if not service is Object or not is_instance_valid(service):return -1
 var catalog:Variant=service.get('catalog')
 if not catalog is Object or not is_instance_valid(catalog) or not is_same(catalog.get('source523'),known.adapter):return -1
 var id:String=record.id
 var adapter:Object=known.adapter
 if not is_same(catalog.by_id.get(id),record) or adapter.revision!=known.revision or not is_same(_open_profile(adapter,id),known.profile) \
  or adapter.bindings.get('source_zip_sha256')!=SOURCE_SHA or not is_same(adapter.bindings.skills.get(id),known.binding) \
  or members.has(0) or members.has(known.id)!=known.has_member or not is_same(members.get(known.id),known.member):return -1
 if known.mastery_only:
  var row:Variant=known.profile.get('row')
  return 0 if is_same(known.binding.get('spell_id'),known.spell_id) and is_same(known.binding.get('row_sha256'),known.row_sha) and row is Dictionary and is_same(row.get('ID'),known.row_id) else -1
 return known.id if source_input_identity.hash()==known.identity and _bound_source_generation()==known.generation else -1

## An adapter may keep a profile put away until it is asked for (player_skills523).
static func _open_profile(adapter:Object,id:Variant)->Variant:
 var open:Variant=adapter.profiles.get(id)
 if open!=null or not adapter.has_method('has_profile') or not adapter.has_profile(str(id)):return open
 return adapter.profile_of(str(id))

func _remember_bound(record:Dictionary,catalog:Object,adapter:Object,binding:Dictionary,profile:Dictionary,id:int,mastery_only:bool)->void:
 var member:Variant=members.get(id)
 if not is_same(catalog.by_id.get(record.get('id')),record) or not (member==null or member is Dictionary and member.is_read_only()) or not (mastery_only or binding.is_read_only() and profile.is_read_only()):return
 _known_bound[record.id]={'record':record,'adapter':adapter,'revision':adapter.revision,'binding':binding,'profile':profile,'has_member':members.has(id),'member':member,
  'id':id,'mastery_only':mastery_only,'spell_id':binding.get('spell_id'),'row_sha':binding.get('row_sha256'),'row_id':profile.row.get('ID'),
  'identity':0 if mastery_only else source_input_identity.hash(),'generation':0 if mastery_only else _bound_source_generation()}

static func _source_id_value(value:Variant)->int:
 return int(value) if (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)) and float(value)>0 and float(value)<=1000000000 else 0

static func _explicit_source_claim(record:Dictionary)->Dictionary:
 # Keep the original two-step resolution: a null direct value may still use
 # the existing valid VERIFIED legacy claim. Presence only blocks the NEW
 # bound fallback; it must not erase an old successful legacy resolution.
 var value:Variant=record.get('source_spell_class_id',record.get('spell_class_id'))
 var identity:Dictionary={}
 var fields:Variant=record.get('fields',{})
 if fields is Dictionary:
  var basic:Variant=fields.get('basic',{})
  if basic is Dictionary:
   var claim:Variant=basic.get('original_skill_id',{})
   if claim is Dictionary:identity=claim
 var verified:bool=identity.get('status')=='VERIFIED'
 if value==null and verified and identity.get('domain')=='SpellClass.ID':value=identity.get('value')
 return {'present':record.has('source_spell_class_id') or record.has('spell_class_id') or verified,'value':value}

func _accepted_bound_source_id(record:Dictionary,mastery_only:bool)->int:
 bound_checks+=1
 # This is the already accepted public canonical binding, not name matching,
 # hash decoding, skill registration, ownership or a new group choice.
 if not is_instance_valid(world):return 0
 var service:Variant=world.get('original_skills')
 if not service is Object or not is_instance_valid(service):return 0
 var catalog:Variant=service.get('catalog')
 if not catalog is Object or not is_instance_valid(catalog):return 0
 var canonical_id:Variant=record.get('id')
 var canonical_rows:Variant=catalog.get('by_id')
 if not canonical_id is String or canonical_id.is_empty() or not canonical_rows is Dictionary:return 0
 var canonical:Variant=canonical_rows.get(canonical_id)
 if not canonical is Dictionary or canonical.get('id')!=canonical_id or _explicit_source_claim(canonical).present:return 0
 var adapter:Variant=catalog.get('source523')
 if not adapter is Object or not is_instance_valid(adapter) or not adapter.has_method('_decode_profile_row') or not adapter.has_method('_profile_payload_problem'):return 0
 var profile_type:Script=adapter.get_script()
 if profile_type==null:return 0
 var constants:Dictionary=profile_type.get_script_constant_map()
 if constants.get('BINDINGS_PATH')!='res://data/skills/player_skills523_bindings.json' or constants.get('SOURCE_SHA')!=SOURCE_SHA:return 0
 var bindings:Variant=adapter.get('bindings')
 var profiles:Variant=adapter.get('profiles')
 if not bindings is Dictionary or not profiles is Dictionary or bindings.get('source_zip_sha256')!=SOURCE_SHA or not bindings.get('skills') is Dictionary:return 0
 var binding:Variant=bindings.skills.get(canonical_id)
 var profile:Variant=_open_profile(adapter,canonical_id)
 if not binding is Dictionary or not profile is Dictionary or not profile.get('row') is Dictionary:return 0
 var bound_sha:Variant=binding.get('row_sha256')
 if not bound_sha is String or bound_sha.length()!=64 or not bound_sha.is_valid_hex_number(false):return 0
 var id:int=_source_id_value(binding.get('spell_id'))
 if id==0 or _source_id_value(profile.row.get('ID'))!=id:return 0
 # For allows() the only possible answers from this binding are id or 0.
 # If neither can impose mastery, avoid validating the whole execution
 # graph. Never return a candidate ID without the complete source checks.
 if mastery_only and not members.has(0) and (not members.has(id) or (members[id] is Dictionary and not bool(members[id].get('IsRequireSpellGroupMastery',true)))):
  _remember_bound(record,catalog,adapter,binding,profile,id,true)
  return 0
 if source_input_identity.get('kind')!='twilight.spell-group.current523.input.v1' or source_input_identity.get('source_snapshot')!='patch523' or source_input_identity.get('archive_sha256')!=SOURCE_SHA or source_input_identity.get('source_sha256')!=SOURCE_SHA:return 0
 var member:Variant=members.get(id)
 var accepted:Variant=_locked_accepts.get(canonical_id)
 if accepted is Array and is_same(accepted[0],profile) and is_same(accepted[1],binding) and is_same(accepted[2],member) \
  and accepted[3]==adapter.get_instance_id() and accepted[4]==adapter.get('revision') and accepted[5]==_bound_source_generation():
  _remember_bound(record,catalog,adapter,binding,profile,id,false)
  return id
 var original:Dictionary=_memoized_spell_row(canonical_id,adapter,binding,profile.get('row_json'),id)
 if original.is_empty() or original!=profile.row:return 0
 if not adapter._profile_payload_problem(canonical_id,profile,original).is_empty():return 0
 if members.has(id) and (not members[id] is Dictionary or members[id]!=original):return 0
 # Only locked inputs are remembered: the same locked object is the same
 # content. Anything still writable is checked completely again every time.
 if profile.is_read_only() and binding.is_read_only() and (member==null or member is Dictionary and member.is_read_only()):
  _locked_accepts[canonical_id]=[profile,binding,member,adapter.get_instance_id(),adapter.get('revision'),_bound_source_generation()]
 return id

# Only the decoded, verified original row is cached. The caller checks the
# current profile payload, source input identity and group member every time.
func _memoized_spell_row(canonical_id:String,adapter:Object,binding:Dictionary,row_json:Variant,id:int)->Dictionary:
 var adapter_id:int=adapter.get_instance_id()
 var revision:int=adapter.get('revision')
 var generation:int=_bound_source_generation()
 if _bound_adapter_id!=adapter_id or _bound_revision!=revision or _bound_generation!=generation:
  _bound_memo.clear()
  _bound_adapter_id=adapter_id
  _bound_revision=revision
  _bound_generation=generation
 if generation<0:return {}
 # Non-string representations all fail decoding, including StringName.
 var document:Variant=row_json if row_json is String else null
 var memo:Dictionary=_bound_memo.get(canonical_id,{})
 if not memo.is_empty() and memo.id==id and memo.binding_sha==binding.row_sha256 and memo.document==document:return memo.row
 var decoded:Variant=adapter._decode_profile_row(canonical_id,document,binding)
 var original:Dictionary={}
 if decoded is Dictionary:
  original=_read_verified_spell_row(id)
  # An unavailable source row can become available on a later call.
  if original.is_empty() or original!=decoded:return {}
 _bound_memo[canonical_id]={'id':id,'binding_sha':binding.row_sha256,'document':document,'row':original}
 return original

func _bound_source_generation()->int:
 # identity() also checks for a changed or explicitly removed archive path.
 if CommonSource.identity().get('source_sha256')!=SOURCE_SHA:return -1
 return CommonSource.cache_generation()

func _read_verified_spell_row(id:int)->Dictionary:
 var original:Dictionary=CommonSource.row('SpellClass',id)
 if original.is_empty() or original.get('TestSpell') is not bool or original.TestSpell or not CommonSource.declared_exclusion('SpellClass',original).is_empty():return {}
 return original


func owns_source(id:int)->bool:
 for record:Dictionary in world.original_skills.catalog.class_records():
  if source_id(record)==id and world.original_skills.catalog.owned(record):return true
 return false
## 매직 마스터(에이션트): "발동형 디버프 선택 가능" (DescData 837172). Its four
## ChildPassiveSpellClassID passives are the 마법사's groups.
const MAGIC_MASTER:int=47402
## 투사: "4대 드래곤의 각성 효과 중 하나를 선택" (드래곤 마스터리 29112). The cost
## tables have no row for its four groups, so a choice and a change are free
## (user decision 2026-12-31) and are not counted.
const FREE_CHOICE:Dictionary={'투사':29112}
func free_choice()->bool:return world!=null and FREE_CHOICE.has(str(world.job_class))
## Why the window's 계열 전환 button cannot open, "" when it can.
func opening_problem()->String:
 if problem.is_empty() and world.job_class=='마법사' and not owns_source(MAGIC_MASTER):return '매직 마스터(에이션트)를 배우면 발동 디버프를 고를 수 있습니다.'
 if problem.is_empty() and free_choice() and not owns_source(int(FREE_CHOICE[str(world.job_class)])):return '드래곤 마스터리를 배우면 각성을 고를 수 있습니다.'
 return problem
## BuffClass IDs of the chosen debuff's passive (사일런스 101711 → 82721): with
## 에이션트 and the row's own SpellLearnCheckByID skill learned.
func chosen_passive_buffs()->Array[int]:
 var result:Array[int]=[]
 var group:int=current_group()
 if world.job_class!='마법사' or group==0 or not owns_source(MAGIC_MASTER):return result
 var source523:RefCounted=world.original_skills.catalog.source523
 for entry:Dictionary in source523.spell_rows(MAGIC_MASTER):
  if str(entry.type.get('Name',''))!='ChildPassiveSpellClassID':continue
  var child:int=int(entry.bonus.Value)
  if int(source523.SOURCE_ROWS.row('SpellClass',child).get('SpellGroupID',0))!=group:continue
  var buffs:Array[int]=[]
  var learned:bool=true
  for row:Dictionary in source523.spell_rows(child):
   match str(row.type.get('Name','')):
    'BuffClassID':buffs.append(int(row.bonus.Value))
    'SpellLearnCheckByID':learned=learned and owns_source(int(row.bonus.Value))
  if learned:result.append_array(buffs)
 return result
func allows(record:Dictionary)->bool:
 var id:int=_resolve_source_id(record,true)
 if not members.has(id) or not bool(members[id].IsRequireSpellGroupMastery):return true
 return int(members[id].SpellGroupID)==current_group() or _all_groups() or current_groups().has(int(members[id].SpellGroupID))
## 아우라키아 64661 (BuffClass 67651 ActivateAllMasterSpellGroup): "4대 드래곤 각성
## 효과 동시 적용".
const ALL_GROUPS:Dictionary={'투사':64661}
func _all_groups()->bool:return _learned_of(ALL_GROUPS)
## Whether the skill `table` names for this class is learned: hits ask this.
func _learned_of(table:Dictionary)->bool:
 if not table.has(str(world.job_class)):return false
 var catalog:RefCounted=world.original_skills.catalog
 var source523:Variant=catalog.get('source523')
 if source523==null:return false
 var id:String=source523.record_for_spell(int(table[str(world.job_class)]))
 return not id.is_empty() and int(catalog.learned.get(id,0))>0 and not catalog.level_locked(catalog.by_id[id])
## SpellGroup 408~438 (Awakening_Valakas ...) all read "용언": told apart by dragon.
const DRAGONS:Dictionary={408:'발라카스',418:'파푸리온',428:'안타라스',438:'린드비오르'}
func candidates()->Array:
 var result:Array=[]
 for row:Dictionary in settings:
  if int(row.GameClassID)!=int(CLASS_IDS.get(str(world.job_class),-1)):continue
  var copy:Dictionary=row.duplicate(true);copy['name']=DRAGONS.get(int(row.SpellGroupID),labels.get(int(row.SpellGroupID),groups.get(int(row.SpellGroupID),{}).get('Name',str(row.SpellGroupID))))
  copy['source_member_count']=members.values().filter(func(member:Dictionary)->bool:return int(member.SpellGroupID)==int(row.SpellGroupID)).size()
  copy['source_has_costs']=costs.any(func(cost:Dictionary)->bool:return int(cost.SpellGroupID)==int(row.SpellGroupID))
  copy['replacement_definitions']=replacements.filter(func(change:Dictionary)->bool:return int(change.GameClassSpellGroupID)==int(row.ID)).duplicate(true)
  result.append(copy)
 return result
# A preview does not mint a transaction token. Before a choice, only show a
# price shared by every available target in this 523 cost table.
func payment_amount(group:int,item:int)->int:
 if free_choice():return 0 if item==26 else -1
 var count:int=int(state.classes.get(str(world.job_class),{}).get('count',0))+1
 var amounts:Dictionary={}
 for row:Dictionary in costs:
  if int(row.ChangeCount)==count and int(row.ItemClassID)==item:amounts[int(row.SpellGroupID)]=int(row.ItemAmount)
 if group!=0:return int(amounts.get(group,-1))
 var common:int=-1
 for choice:Dictionary in settings:
  if int(choice.GameClassID)!=int(CLASS_IDS.get(str(world.job_class),-1)):continue
  var next:int=int(amounts.get(int(choice.SpellGroupID),-1))
  if next<0 or (common!=-1 and next!=common):return -1
  common=next
 return common
func quote(group:int,item:int=26)->Dictionary:
 if excluded_input_items.has(item):
  var reason: String = '원문 시험·더미 제외 결제 재료는 연결하지 않습니다.'
  return {'error':reason,'ok':false,'reason':reason}
 if not problem.is_empty():return {'error':problem}
 if save_blocked:return {'error':'손상된 계열 저장을 보호 중입니다.'}
 if policy.payment_mode=='adena_only' and item!=26:return {'error':'현재 TWILIGHT 설정은 아데나 결제만 허용합니다.'}
 var selected:Dictionary={}
 for row:Dictionary in candidates():
  if int(row.SpellGroupID)==group:selected=row;break
 if selected.is_empty():return {'error':'현재 직업에 없는 계열입니다.'}
 if current_groups().has(group):return {'error':'이미 선택한 계열입니다.'}
 if selected.CheckSpellLearned and not owns_source(int(selected.CheckLearnSpellClassID)):return {'error':'원본 ID가 확인된 선행 보유스킬이 필요합니다: %d' % int(selected.CheckLearnSpellClassID)}
 if free_choice() and not opening_problem().is_empty():return {'error':opening_problem()}
 var count:int=int(state.classes.get(str(world.job_class),{}).get('count',0))+int(not free_choice())
 var amount:int=payment_amount(group,item)
 if amount<0:return {'error':'이 계열·회차·재료의 원본 비용 정의가 없습니다.'}
 var consumed:Array=[]
 if item==26:
  if int(world.gold)<amount:return {'error':'아데나가 부족합니다: %d 필요' % amount}
 else:
  if not items.has(item):return {'error':'원본 재료 정의가 없습니다.'}
  if bool(items[item].get('TestItem',false)) and not policy.allow_test_materials:return {'error':'원본 테스트 재료는 기본 실행 정책에서 사용할 수 없습니다.'}
  consumed=material_instances(item,amount)
  if consumed.size()!=amount:return {'error':'원본 ID가 확인된 잠금 해제 재료가 부족합니다.'}
 # Hunting changes the wallet and the bag: quote() checks that they still pay.
 var token:String=JSON.stringify([world.job_class,state,world.original_skills.catalog.export_state()]).sha256_text()
 return {'error':'','group':group,'item':item,'amount':amount,'count':count,'job':str(world.job_class),'token':token,'consumed_instances':consumed}
func material_instances(item:int,amount:int)->Array:
 var result:Array=[];var counts:Dictionary={};var physical_counts:Dictionary={}
 for entry:Variant in world.item_instances.values():
  if entry is Dictionary:
   var name:String=str(entry.get('name',''))
   physical_counts[name]=int(physical_counts.get(name,0))+1
 for id:Variant in world.item_instances:
  var instance:Variant=world.item_instances[id]
  if not instance is Dictionary:continue
  var record:Variant=instance.get('record')
  if not record is Dictionary or record.get('source')!='lineagem_patch523' or record.get('source_snapshot')!='patch523' or record.get('sourceId')!='m523:item:'+str(item) or NATIVE_FIELDS.full(record).get('source_original_item')!=items[item]:continue
  var raw_id:Variant=record.get('source_item_class_id')
  if not (raw_id is int or raw_id is float) or not is_finite(float(raw_id)) or float(raw_id)!=float(item) or instance.get('name')!=record.get('name'):continue
  var name:String=instance.name
  if world._item_locked(name,str(id)) or world._item_locked(name):continue
  if world.has_method('_is_instance_equipped') and world._is_instance_equipped(str(id)):continue
  var quantity:Variant=world.inventory.get(name,0)
  if not (quantity is int or quantity is float) or not is_finite(float(quantity)) or float(quantity)!=floorf(float(quantity)) or float(quantity)<1:continue
  if float(physical_counts.get(name,0))>float(quantity):continue
  counts[name]=int(counts.get(name,0))+1
  if float(quantity)<float(counts[name]):continue
  result.append(str(id))
  if result.size()==amount:break
 return result
func available_candles()->int:
 var total:int=0
 for uid:String in material_instances(1122,world.item_instances.size()):
  var entry:Dictionary=world.item_instances[uid]
  if entry.has(STACK.RECEIPT) or entry.has(STACK.QUANTITY):
   total+=int(STACK.proof(world,uid).get("remaining",0))
  else:total+=1
 return total
func commit(plan:Dictionary)->String:
 if busy:return '전환 처리 중입니다.'
 var fresh:Dictionary=quote(int(plan.get('group',-1)),int(plan.get('item',26)))
 if not fresh.get('error','').is_empty():return fresh.error
 if fresh.get('token')!=plan.get('token') or fresh.get('amount')!=plan.get('amount'):return '상태가 변경되었습니다. 비용을 다시 확인하세요.'
 busy=true
 var staged:Dictionary=state.duplicate(true);staged.classes[fresh.job]=_chosen_row(fresh.job,int(fresh.group),int(fresh.count))
 var skills:Dictionary=world.original_skills.catalog.export_state()
 var school:String=ELEMENTS.get(str(groups[int(fresh.group)].Name),'')
 if not school.is_empty():skills.schools[fresh.job]=school
 var gold:int=int(world.gold)-(int(fresh.amount) if int(fresh.item)==26 else 0)
 # A physical 523 candle may share a receipt with the remaining stack.
 # Stage the exact unit and its ledger together with the character's change.
 var payload:Dictionary={'spell_group_conversion':staged,'original_skill_state':skills,'gold':gold}
 var requests:Array=[]
 var legacy:Array=[]
 for uid:String in fresh.consumed_instances:
  var entry:Dictionary=world.item_instances[uid]
  if entry.has(STACK.RECEIPT) or entry.has(STACK.QUANTITY):
   var proof:Dictionary=STACK.proof(world,uid)
   if proof.is_empty():
    busy=false
    return '결제 재료를 확인할 수 없습니다.'
   requests.append({'physical_id':uid,'quantity':1,'expected_quantity':proof.remaining,'expected_remaining':int(proof.remaining)-1,STACK.RECEIPT:proof.receipt})
  else:legacy.append(uid)
 if not requests.is_empty():
  var paid:Dictionary=STACK.stage_debit(world,requests)
  if not paid.get('ok',false):
   busy=false
   return '결제 재료를 확인할 수 없습니다.'
  payload.merge(paid.overrides)
 else:
  payload.inventory=world.inventory.duplicate(true)
  payload.item_instances=world.item_instances.duplicate(true)
 for uid:String in legacy:
  var name:String=payload.item_instances[uid].name
  payload.inventory[name]=int(payload.inventory[name])-1
  if int(payload.inventory[name])==0:payload.inventory.erase(name)
  payload.item_instances.erase(uid)
 var error:Error=world._save_game(true,payload)
 if error!=OK:busy=false;return '저장 실패로 전환과 비용 차감을 취소했습니다.'
 state=staged;world.gold=gold;world.inventory=payload.inventory;world.item_instances=payload.item_instances;world.original_skills.catalog.schools=skills.schools.duplicate(true)
 if payload.has("consumable_state"):world.consumable_service.import_state(payload.consumable_state)
 world.original_skills.catalog.revision+=1
 world.original_skills.catalog.stat_signature='';world.original_skills.catalog.resolved_signature=''
 # 어스 실드 (땅) lets a bow wear a shield; another element does not.
 if world.has_method('_enforce_shield_weapon_compatibility'):world._enforce_shield_weapon_compatibility(false)
 world._update_hud("spell_group_conversion.commit");busy=false
 return ''
