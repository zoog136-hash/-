extends VBoxContainer
const UI=preload('res://scripts/ui/renewal_theme.gd')
const IMAGES=preload('res://scripts/ui/source523_image_assets.gd')
const PAYMENTS={26:'아데나',1122:'회상의 촛불'}
static func methods(service:RefCounted)->Array[int]:
 var result:Array[int]=[26]
 if service.free_choice():return result
 if service.policy.payment_mode!='adena_only' and service.items.has(1122) and not service.excluded_input_items.has(1122):result.append(1122)
 return result
var world:Node
var choices:OptionButton
var payment:OptionButton
var message:Label
var confirm:Button
var dialog:ConfirmationDialog
var pending:Dictionary={}
func configure(owner:Node)->void:
 world=owner;name='SpellGroupConversionView'
 var title:=Label.new();title.text={'요정':'속성 변경','마법사':'디버프 변경'}.get(world.job_class,'각성 선택');add_child(title)
 choices=OptionButton.new();choices.name='SpellGroupCandidates';choices.custom_minimum_size.y=44;add_child(choices)
 payment=OptionButton.new();payment.name='SpellGroupPayment';payment.custom_minimum_size.y=44
 for id:int in methods(world.spell_group_conversion):payment.add_item(PAYMENTS[id],id)
 add_child(payment)
 message=Label.new();message.name='SpellGroupQuote';message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;add_child(message)
 var policy:=Label.new();policy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 policy.text='전환해도 학습 기록·퀵슬롯·자동사용 지정은 보존합니다. 비선택 계열의 보유스킬은 삭제하지 않고 사용 조건만 바뀝니다. 회차는 이 캐릭터의 직업별로 기록하는 TWILIGHT 정책입니다.';add_child(policy)
 confirm=UI.button('전환 내용 확인',show_confirmation);confirm.name='SpellGroupReview';add_child(confirm)
 dialog=ConfirmationDialog.new();dialog.name='SpellGroupConfirm';dialog.title='스킬 계열 전환 확인';dialog.ok_button_text='비용 지불 후 전환';dialog.cancel_button_text='취소';add_child(dialog)
 dialog.confirmed.connect(apply);dialog.canceled.connect(func()->void:pending.clear();refresh_quote())
 choices.item_selected.connect(func(_index:int)->void:refresh_quote());payment.item_selected.connect(func(_index:int)->void:refresh_quote())
 for row:Dictionary in world.spell_group_conversion.candidates():
  choices.add_item(str(row.name)+(' · 비용 정의 없음' if not row.source_has_costs and not world.spell_group_conversion.free_choice() else ''),int(row.SpellGroupID))
 refresh_quote()
func _refresh_payment_images()->void:
 if not IMAGES.selected():
  if payment.has_meta('source523_payment_item_images'):
   for index:int in range(payment.item_count):payment.set_item_icon(index,null)
   payment.remove_meta('source523_payment_item_images')
  return
 var images:Dictionary={}
 # quote() compares these existing payment values with
 # GameClassSpellGroupCostView.ItemClassID, not SpellGroupID.
 for index:int in range(payment.item_count):
  var resolved:Dictionary=IMAGES.describe_item_class(payment.get_item_id(index),payment.get_item_text(index))
  payment.set_item_icon(index,resolved.get('texture') as Texture2D)
  var evidence:Dictionary=resolved.duplicate(true);evidence.erase('texture')
  evidence['presentation_role']='spell_group_conversion_payment'
  evidence['payment_index']=index
  images[index]=evidence
 payment.set_meta('source523_payment_item_images',images)
func _bind_payment_action(button:Button,plan:Dictionary)->void:
 button.icon=null
 if button.has_meta('source523_payment_item_image'):button.remove_meta('source523_payment_item_image')
 if not IMAGES.selected() or not str(plan.get('error','')).is_empty():return
 # quote.item is GameClassSpellGroupCostView.ItemClassID, independent of
 # the selected SpellGroupID. Do not choose a group or effect Sprite image.
 var value:Variant=plan.get('item')
 if not IMAGES.PACK._integer(value) or int(value)<=0:return
 var image:Dictionary=IMAGES.describe_item_class(int(value))
 button.icon=image.get('texture') as Texture2D
 button.expand_icon=true
 var evidence:Dictionary=image.duplicate(true);evidence.erase('texture')
 evidence['presentation_role']='quoted_spell_group_payment'
 button.set_meta('source523_payment_item_image',evidence)
func refresh_quote()->void:
 _refresh_payment_images()
 pending.clear()
 _bind_payment_action(confirm,{})
 _bind_payment_action(dialog.get_ok_button(),{})
 if choices.item_count==0:
  message.text=world.spell_group_conversion.problem if not world.spell_group_conversion.problem.is_empty() else '현재 직업에는 원본 계열 전환 설정이 없습니다.';confirm.disabled=true;return
 var plan:Dictionary=world.spell_group_conversion.quote(choices.get_selected_id(),payment.get_selected_id())
 _bind_payment_action(confirm,plan)
 confirm.disabled=not plan.get('error','').is_empty()
 message.text=payment_error(plan.error) if confirm.disabled else '비용 없이 바꿉니다.' if world.spell_group_conversion.free_choice() else '%d회 전환 · %s × %d · 아데나 보유 %d' % [plan.count,PAYMENTS[plan.item],plan.amount,world.gold]
func show_confirmation()->void:
 if choices.item_count==0:return
 pending=world.spell_group_conversion.quote(choices.get_selected_id(),payment.get_selected_id())
 if not pending.get('error','').is_empty():message.text=payment_error(pending.error);return
 _bind_payment_action(dialog.get_ok_button(),pending)
 dialog.dialog_text='%s → %s\n%s × %d를 지불합니다. 저장 성공 시에만 적용합니다.\n기존 학습·퀵슬롯·자동사용 지정은 보존합니다.' % [world.job_class,choices.get_item_text(choices.selected),PAYMENTS[pending.item],pending.amount]
 if world.spell_group_conversion.free_choice():dialog.dialog_text='%s로 바꾸시겠습니까? 비용은 없습니다.' % choices.get_item_text(choices.selected)
 dialog.popup_centered(Vector2i(520,230))
func apply()->void:
 if pending.is_empty():return
 var plan:Dictionary=pending;pending={};confirm.disabled=true
 var result:String=world.spell_group_conversion.commit(plan)
 refresh_quote();message.text='계열 전환을 저장했습니다.' if result.is_empty() else payment_error(result)
static func payment_error(reason:String)->String:
 if reason=='원본 ID가 확인된 잠금 해제 재료가 부족합니다.':return '사용 가능한 회상의 촛불이 부족합니다.'
 return reason
