# 오림의 흔적 / 랭킹·PvP: game-47cdd35e + a8 에 없는 원본
기준: zoog136-hash/Twm 릴리스 `game-47cdd35e`(6조각), `-addon-a7`, `-addon-a8` 의 ZIP 중앙 디렉터리와 조각별 목록(source523_part.json, 멤버마다 sha256)을 직접 읽음.
본체 152,590개 + 설치 때 복사되는 5,419개. a7(511개)·a8(532개)은 전부 startup_bakes 뿐, 그림 0개 → a7 폰과 a8 폰의 빠진 목록은 같다.
경로는 /home/user/source523-full/ 기준. 모든 행은 실제 파일로 크기·sha256 재확인.

## 요약
- 꼭 필요한 파일 107개, 13,751,326 바이트. 조건부 9개, 1,679,563 바이트. 합 116개, 15,430,889 바이트.
- 구운 스프라이트 없음: 49개(원본은 뱅크에 있음, 굽기 결과 파일이 아직 없어 크기·sha 없음). 원본 뱅크에도 없음: 4개.
- 투사체 13개는 묶음은 있으나 loop=false 항목뿐(코드는 loop=true 요청).

## 1. 꼭 필요한 파일
| 원본 경로 | 바이트 | sha256 | 필요한 화면 |
|---|---|---|---|
| `images/originals/Image/UIImage/Img_Orim_Character02_Balthazar.png` | 69,034 | `8cf3e24140df907b6e429b8832ad51dd3195875a3026ad4ae2428e439d5e8c88` | 오림 입장/영웅 선택: 영웅 카드 |
| `images/originals/Image/UIImage/Img_Orim_Character03_Melchior.png` | 68,779 | `ac516f236b00321b57b5bcb1ece1d09fa8d351ace6a68cbe75c8665e6bcea4a0` | 오림 입장/영웅 선택: 영웅 카드 |
| `images/originals/Image/UIImage/Img_Orim_Character04_Sema.png` | 70,021 | `41aa19d60368ff224062c46ceede4747863a19f5d842b05ff139e612aedc46e8` | 오림 입장/영웅 선택: 영웅 카드 |
| `images/originals/Image/UIImage/Img_Orim_Character05_Random.png` | 48,374 | `30ccb85f7902c81f52dee4aabf6739ca0c063d4bf247a0e35a84d7f7f679eea9` | 오림 입장/영웅 선택: 영웅 카드 |
| `images/originals/Image/UIImage/Img_Orim_Chapter03.png` | 1,237,495 | `1d67e3b31bf316be536a9ee2765fb5b9fdb059db3782f6d61eb6e27531c4aefc` | 오림 입장 창: 장 배경 |
| `images/originals/Image/UIImage/Img_Orim_Chapter04.png` | 1,125,609 | `1120679a7dd63d447ca8677feea52cefc702e48249e86d8013ad29b3fbf7cc99` | 오림 입장 창: 장 배경 |
| `images/originals/Image/UIImage/Img_Orim_Chapter05.png` | 1,017,273 | `1f5c9e4a1fce88cfd927134efd620bed0782bf240cf98b82b845d63365b97ea0` | 오림 입장 창: 장 배경 |
| `images/originals/Image/UIImage/Img_Orim_Chapter06.png` | 1,415,598 | `6c255fab8183d580bf69a16c3fd7b4976c0ab8109249b65b929d2bf2aebddf58` | 오림 입장 창: 장 배경 |
| `images/originals/Image/UIImage/Img_Orim_Chapter07.png` | 1,060,379 | `a5c326aba33b8f42f635c22422442b31d2dd5abcd095a4428b86e8e97bef709f` | 오림 입장 창: 장 배경 |
| `images/originals/Image/UIImage/Img_Orim_Chapter08.png` | 1,139,980 | `d210b0729946d6658ba72b759846c009ce9f861785100b94259161f24b869bb9` | 오림 입장 창: 장 배경 |
| `images/originals/Image/UIImage/Img_Orim_Chapter09.png` | 1,109,417 | `148537a7324bbe042e6e857911d610078bd3e6b86d4a8e7b481b63fc3b4b5176` | 오림 입장 창: 장 배경 |
| `images/originals/Image/UIImage/Img_Orim_Chapter10.png` | 1,096,291 | `573a96364f49a7bb64e107db288c090b1ffc97dbc305b6e5f4c29cef7a2a547c` | 오림 입장 창: 장 배경 |
| `images/originals/Image/UIImage/Hud_Cha_OrimBalthazar.png` | 9,427 | `6d77215c7ab540b2cef2fa51d964df3341902e21f374da6f49940c3a60810f71` | 오림 HUD: 영웅 초상 |
| `images/originals/Image/UIImage/Hud_Cha_OrimMelchior.png` | 9,460 | `369bea1b9664837874d4a41844d6bd6b5f756572fd45927e58aeaa7f305d41e4` | 오림 HUD: 영웅 초상 |
| `images/originals/Image/UIImage/Hud_Cha_OrimSema.png` | 9,591 | `637a098a7219509af91d2b328929bba40d23766a092f5d9517704beb1e095c83` | 오림 HUD: 영웅 초상 |
| `images/originals/Image/UIImage/Hud_Cha_OrimXeon.png` | 9,495 | `9eeec1784046acae26b4fd017ef3aa9d1747457e80f062814930af8d5c5d2419` | 오림 HUD: 영웅 초상 |
| `images/originals/Image/UIImage/Hud_Cha_OrimMave.png` | 9,673 | `5bf70b6eb92f9cfd2ce4b6c461aae816a6b2c33f662c3a47e3273edbd96b5abd` | 오림 HUD: 영웅 초상 |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Gereng.png` | 75,752 | `48d60b983e400e01808556d0884ba12f0a81d17464a8e2bacaf53b465074c3b4` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Berith.png` | 134,084 | `5bd46bb692a2734c4807f0125d1806d902569549f6c37daf9469b9ab92b179b2` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Ivy.png` | 115,319 | `28886983982ab179eb7400905beb1cfede0eae84097b1fe80bde14188dc24ee2` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_GuardCap.png` | 150,889 | `d0c3812ccb59aafc93d7ace7b255687cedeecde40df200b045190df2da851695` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Deporoju.png` | 82,642 | `6e3f7919408c31d3e0e5b3df2e5474f756e37b6237a27eeb78f9ccc50f6feaf9` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Gunter.png` | 128,052 | `e531ae269c0e95968cd9254ffa80bb33ab16391d85048db728199a462584277c` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Ecilote.png` | 107,199 | `9d5d38886f00a65eec0ef9129cb0dc85c834eb632d87cddd5c4995e3556e3bb5` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Lily.png` | 84,506 | `9f2f080525f13851e7fbae63a9babbd0137c321d260b41529e95c42ef82f82f7` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_DeathK.png` | 262,575 | `48398aabf24f81209f84163daae318152abd07139970d159dcba5a001e784a4e` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_KenRauhel.png` | 59,965 | `d2ee54306b2d27f28b5e0f2736555df951a10c6cd8bc31a337fba5f5d018ee09` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Kelenis.png` | 62,605 | `e929747afa34f796f9068c8e40f51d4f96e42fd2ca0d5ce513a86db7f7c02109` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_DivineC.png` | 158,580 | `47d7265555ecdb959397a286371e503584c724278685ddced99ca8de7b13a2ed` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_NightS.png` | 168,086 | `ef53f40bff7f448ffd90941d54e43892dc91a3c4d263634c8419599b19eb73b7` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_PhantomK.png` | 132,226 | `ff7b909d74db94f8d7f5533ab236b4e2820fa58974bab598e157ea7c2f28a677` | 오림 진행: 보스 대사 그림(우측 띠) |
| `images/originals/Image/UIImage/Cutscene_OrimBoss_Orim.png` | 52,153 | `1a49eefe046a50634e86f8cd0444687cef12d6aac68c93cce7c05c9d80006675` | 오림 진행: 보스 대사 그림(우측 띠) |
| `ui_icons/complete_pack/originals/UI/Effect/Common_Effect_texture/Fx_Slot_Mecro_Line.png` | 1,141 | `4752a725c488251e1bf19eedee03d739b0c34121b2294405f81ca9946c8266dc` | 오림 영웅 선택: 카드 테두리 움직임(Mission_Dungeon_TracesOrim_Btn) |
| `ui_icons/complete_pack/originals/UI/MainImg/Hud_quest_BG.png` | 3,342 | `bed4d1381909d6e2df86355bdf8b4f21da401a5f7d42f2c38d399ec5c1c12483` | 오림 진행: 남은 시간 배경(Hud_Mission_Time) |
| `ui_icons/complete_pack/originals/UI/UI_Resource/Atlas_Z_Fx_Seet_Cutscene_Orim.plist` | 9,973 | `8592f0673b73f58dc69ccbadc4a5c5452172c3e3d7d9534a67d308d150512830` | 오림 진행: 영웅 컷신 배너 + 좌우 대사 띠(CutScene_OrimHero_*, Set_L_Top_Orim_Character, Set_R_Top_Orim_Boss) |
| `ui_icons/complete_pack/originals/UI/UI_Resource/Atlas_Z_Fx_Seet_Cutscene_Orim.png` | 1,996,933 | `7507a5fd951c9b8881287d88db4ae43e8c0ab8d486cee5abd7f3c61ac4e93794` | 오림 진행: 영웅 컷신 배너 + 좌우 대사 띠(CutScene_OrimHero_*, Set_L_Top_Orim_Character, Set_R_Top_Orim_Boss) |
| `ui_icons/complete_pack/originals/UI/UI_Resource/Atlas_Z_Fx_Seet_OrimSoul.plist` | 6,863 | `d35137a2e7eed50f0bc58fb5bcb89700086e92fa4673b0ee8de5935d500d7b50` | 오림 진행: 경험치 혼 날아오기(Fx_OrimSoul_Routing) |
| `ui_icons/complete_pack/originals/UI/UI_Resource/Atlas_Z_Fx_Seet_OrimSoul.png` | 96,353 | `40ca124911250043d2afbb0cbc4632151960a252d715423d995e7fb2c85266cd` | 오림 진행: 경험치 혼 날아오기(Fx_OrimSoul_Routing) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_001.png` | 3,747 | `735564d222c55f393c2d7e2a9b484ab144ebe2ffd512988314bf348d02f2dcb8` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_002.png` | 3,764 | `8386b6e26bc32db5c2e26ba520826d14b02228fb13bbf2261381c0c3572e7db6` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_003.png` | 3,792 | `b0d8a5648b1c931aae946bb5a71225afe05f691bdb7fd750656aba0e29506070` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_004.png` | 3,927 | `21a496bb3bd9f21fa7be2939f9dd9e1d6d993b51076f563d15625d0c2be716a3` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_005.png` | 3,981 | `f07f7a2ec456779241df4246c54e8edb0e8dbea2ea92daa93984a1870520cad6` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_006.png` | 4,054 | `b459a7ecd9090c5cf076bb71c40cffcf4a61f2f66299f4eb00d356757bddd541` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_007.png` | 4,076 | `2b685ed1f759561bae317987e5d801c7893febd6758eb088d4b653b49919bac4` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_008.png` | 4,107 | `24d6b3f753ec4ca3b10e80f39691e882adbffe9b07bc70c7c6a546d4cf6559d4` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_009.png` | 4,077 | `a47a1b8f20f84968ca3e576e36b01554cdf2e2331d439059d394e0f05dcb61ec` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_010.png` | 4,062 | `f16e180cf98420fdf8b6983af6f48516ff5bebeb2cd17add2e9fdec96c3c0f10` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_011.png` | 4,090 | `efb7145330b69f07d3d21ab747b02168c98946106444d408d02f04467441046f` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_012.png` | 4,096 | `f22178cba838f1a19399f58d71a181a7e0bea4e1595e8fddff987feb2bf7fe9f` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_013.png` | 4,170 | `5f688311f51090fafc890750a47798440e4102fa81bfe9af67ee26fe79f44836` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_014.png` | 4,202 | `5a4e965bbca3fa9e645a4ab760781974177ade9aab7284ca5335e31e85a38592` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_015.png` | 4,235 | `67322e5287cfff76cd4703262c281ef9e01354309baaef81e4952d03a43a77eb` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_016.png` | 4,163 | `9f979a76c55a100ba97b6681888ed4ddfe52df3923b8c921112ccce05d7a6ce9` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_017.png` | 4,192 | `840656ce9883a7413df7034f9ffdc72a8efce508421a8ea3e97787dcc57ada47` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_018.png` | 4,140 | `9be3e586491a7351eaea267662381b9c56fb2cf3ce33c5dc22275626a0ac06d5` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_019.png` | 4,096 | `a856ade6f609eab61455558ed278870b4fcf541eec6a77a6ca36aebc5c79959a` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_020.png` | 4,105 | `eb408885fda1e5fe720489bf14211b05e2353a7671c02687624ed722e6e570ee` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_021.png` | 4,125 | `ee5b1a5ca2c200c41af4733e0e0f7b6d2d61eb34d11d92926f86a4fa59c2b01b` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_022.png` | 4,045 | `f7a928a5e320008a774cdcdb112a8b5f1c7b346fc46c51560e35bb08b21e4b8d` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_023.png` | 4,033 | `bb5fdb5983c2cfd60f5fb5a14e85f02d572abb6237f28b304af76169385f972e` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_024.png` | 4,101 | `e541475a7e1122efd432772cd7d751230c165f89bd41b1222aa29dc969112a48` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_025.png` | 4,057 | `f17455e4bc50ad5cd8ce3c21363a5bf68a79c0694449d2353bd123d49f70965b` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_026.png` | 4,086 | `e445dcd922daef227223fde1533c0435074a9d9612dd2f3e0073e9f3b47210e3` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_027.png` | 4,128 | `05a6e360156d5c8c037f92a15e6df0cfd6f0fb75619f0021d08880bd86b725c0` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_028.png` | 4,124 | `f60f84ecb6d380fbed961fe553714c9e72d6f3d019406d1edb5f0c0f4b4fc24b` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_029.png` | 4,094 | `d11003ab212ad315a544136943f296a51bffac12d92237e4cc9c10100acb7fe3` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_030.png` | 4,140 | `c7144c59b5fb8e8401a7742cc5ce72a7a02908f4f32b328fc662dd340aa8b496` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_031.png` | 4,092 | `163f91688ef796a3ab70266373574ea15601f06aa72c4bc2bb65b8783dae155b` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_032.png` | 4,061 | `38f311e1084a00fe6b391a0cf88f99256d6fd212a281f100dd3138ba53602da0` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_033.png` | 4,024 | `e3a7107d5599aecbb324344899e848c3d8b3d5830204ebda3fc4a6ad9d40d092` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_BarEnd_034.png` | 4,015 | `2cc5071729d70d9e3c778a2c8552990c89c8059bc814766e05d5868db311e82f` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_001.png` | 5,695 | `b87dd59a41776a4423085840fbd64e6395d28bbcdf4e61406670bb61888e6cdf` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_002.png` | 5,692 | `65015bb6be2725828c55828ea3a2f2c28c02d164907fb3b6e90d9db551816c67` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_003.png` | 5,727 | `a69eba3d21033b7b71a26d7e0cc20cbefc0a6ffb08f6626cf9f30742fc38053d` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_004.png` | 5,814 | `6984c0fbfcc4ff18948f28bf413fc480b869d9103e630cb23946bcf3c23d8946` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_005.png` | 5,852 | `ea88fcf2733b9285daab1fd7792291e990b1ca2a7ded8087e6c11c8f31d6d04d` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_006.png` | 5,846 | `3fef884c39f0ac623501cebb19ffd6578ec88dabd757ef4458fbf7a153e20d8c` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_007.png` | 5,977 | `6e288f005b72baa02482af2cdf7d0f885210219d5d8d609573a47043756b3ba2` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_008.png` | 6,001 | `540aea5b57087103201d8cfcdf5f0437ca08c79e918d53c9449115ed4fe0ed54` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_009.png` | 6,054 | `c5fc96f62da2b9621e1fd701e8d113a3b21b2458d0281be241f4dbf0655f605e` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_010.png` | 6,098 | `f0b68a9ca9b69563ab38ae759e8e7dd45d8659374efbdeee2fa8f16180dd2dca` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_011.png` | 5,909 | `f40a1361c65a6ca2cb2d3b8258599d05eba6d436e8858dd9a77325674d17e548` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_012.png` | 5,806 | `031aeb701f9a8abe19195a2297f00c48c1844d6c92839df17ce2b262a2857d6e` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_013.png` | 5,653 | `66305002f7236dae80e13cc0a8fce9887899fb5d83be4e3b69c4c3e78918115c` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_014.png` | 5,545 | `2496cf0d4a3a28083657db7c01a118ee9632dbeca5082e6ebac969a8c75001dc` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_015.png` | 5,476 | `a91301d861149bffa48763463269e544f5c9ee0f0fc5f96797c7c93d79244fad` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_016.png` | 5,381 | `dde5123000eaed23d23a1d42df76356bf7ec09157c320099a37b85a00131592e` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_017.png` | 5,238 | `b338c1bd4c40d8466461c6d10784f51452a3a2d1820d0de544fb27c577773c3c` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_018.png` | 5,114 | `93159b93bd773e3a9483058b33b49747111f1d284abc51d01df5fdc7e0b57932` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_019.png` | 5,112 | `2d9ee1e8b9d0e27f76d6f362b0d544b64a46fee92ceae28850f01a3d52f7d577` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_020.png` | 5,120 | `4c131a8b67b5b87dfb11d330ddb0a90ee442725811a40e819bbe395432a85fae` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_021.png` | 5,411 | `d094a74640f22d704cdc7db5fc60d749f50a70e02c5fb3f8ab19b9dd3303df5e` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_022.png` | 5,675 | `8b842db8b5a2105e67a385d929b41258d46048e50f5cffded5915e1776023098` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_023.png` | 5,616 | `ec13fdadba02a02b8c0ed9261d380454b71ff43394b87effcb39399a91e71058` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_024.png` | 5,623 | `646220df71d4560e6330b1c417e527878f2f08b3d4e28a6d4423416ac90991e7` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_025.png` | 5,500 | `00c4289fe0683b4d8155b90ad9f790486532a5515ae56d5d2e942d8128d9c96f` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_026.png` | 5,521 | `68d7c70a66b13a81a98e65835027a3ad32917dcf705f8c88b715937948e850e4` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_027.png` | 5,568 | `18459e433f1410207d8c1905fca6188359dce21b14c1ed1c6247177b9ba1d614` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_028.png` | 5,583 | `58c9edb007ad88245cb9125b7c233fab1cf12332fe41a6b922d9a53f018575e3` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_029.png` | 5,509 | `173ca0767b5c56c1e6ee1edc724576827befa87e1ca322a7b34ca15c72cf44fa` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_030.png` | 5,621 | `47968d8239dbec288f4138ddaf83e4f57837a6c6b339038d75c205384ff7a80e` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_031.png` | 5,648 | `c716696f18463aba4a50d5ee421980c894deacddf1fd572b03c14d928c695ec9` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_032.png` | 5,692 | `8536fedf15071ed8b31c55c13a169c3f1a4adbff005bd6d05dee1779b264449d` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_033.png` | 5,786 | `8bb570a7cae53ffc283e52a38e58c0438dc556df8306e028b253f7c708acfadd` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/complete_pack/originals/UI/Effect/Sprite/FX_Hud_Bar_034.png` | 5,764 | `5de9ead1d7c0da85dded6895afda961eb92a3344d0460ff51628dbee4fa546ff` | 오림 진행: 상단 경험치 막대 움직임(Set_T_Top_TracesOrim) |
| `ui_icons/inputs/members/UI/Main/Set_T_Top_TracesOrim.csb` | 26,364 | `f0ea8f540170c72529c4255a5f0e8af70f076105dc59f75050c76f4462d58d7d` | 오림 진행: 상단 막대 장면 자체(폰의 original_ui.json 두 개 모두 이 장면 기록이 없음) |

## 2. 조건부
| 원본 경로 | 바이트 | sha256 | 필요한 화면 |
|---|---|---|---|
| `ui_icons/complete_pack/originals/UI/MainImg/RankingBoard_MaxHpPlus.png` | 7,429 | `2bc8fc1fc6aa5f97ec82cd21dd01e97c4b8085055eb273884780ef090a303ea0` | 랭킹 목록 기본 그림(Ranking_List_*) - 코드가 images 팩의 같은 아이콘(폰에 있음)으로 바꾸면 불필요 |
| `ui_icons/complete_pack/originals/UI/MainImg/RankingBoard_PvpDamage.png` | 7,245 | `79962d8569a23a01d2a33181f3739bafbc7ff9650c3661c933c6677e00bee205` | 랭킹 목록 기본 그림(Ranking_List_*) - 코드가 images 팩의 같은 아이콘(폰에 있음)으로 바꾸면 불필요 |
| `ui_icons/complete_pack/originals/UI/MainImg/RankingBoard_PvpReduction.png` | 8,342 | `4dd7b39e6626da2f253a862c94e971924293983863c92b7afe39a16cace228bb` | 랭킹 목록 기본 그림(Ranking_List_*) - 코드가 images 팩의 같은 아이콘(폰에 있음)으로 바꾸면 불필요 |
| `ui_icons/complete_pack/originals/UI/MainImg/RankingBoard_Str.png` | 7,744 | `3ae56590d5f178cfc4b6472402a802deb1507eb9fb05962f22e612a14cb66e96` | 랭킹 목록 기본 그림(Ranking_List_*) - 코드가 images 팩의 같은 아이콘(폰에 있음)으로 바꾸면 불필요 |
| `ui_icons/complete_pack/originals/UI/UI_Resource/Atlas_Z_Fx_Seet_NickName_Orim.plist` | 5,978 | `d87505694aa9c61d6a3563190e2405cb481e6b19db8572736103512d8e95675d` | 오림 호칭 반짝임(Fx_NickName_Orim) - 이 장면을 쓸 때만 |
| `ui_icons/complete_pack/originals/UI/UI_Resource/Atlas_Z_Fx_Seet_NickName_Orim.png` | 29,000 | `21aa976bb7d95faa7ee1b1073e507fbdb04de39d0b86c4d87ae779f154472e75` | 오림 호칭 반짝임(Fx_NickName_Orim) - 이 장면을 쓸 때만 |
| `ui_icons/inputs/members/UI/Spine/Spine_Lucky_Reward_Box.atlas` | 1,388 | `7a94b0519de20741cd36b6a45aa84544ad5e6af72a24be19dbce4f521fe14b42` | 오림 행운 보상 상자(Hud_TracesOrim_RewardBox) - Spine 재생을 붙일 때만 |
| `ui_icons/inputs/members/UI/Spine/Spine_Lucky_Reward_Box.png` | 1,589,260 | `111f7ca6d1767b87c497e1498804b95408a2eafebd2d613a6564839cf9d024b8` | 오림 행운 보상 상자(Hud_TracesOrim_RewardBox) - Spine 재생을 붙일 때만 |
| `ui_icons/inputs/members/UI/Spine/Spine_Lucky_Reward_Box.json` | 23,177 | `d57f261f9f9213ebce99f9d2eb10e1e7278257579fc59726b258dc1f6cd5ed05` | 오림 행운 보상 상자(Hud_TracesOrim_RewardBox) - Spine 재생을 붙일 때만 |

## 3. 구운 스프라이트 없음 (cooked/v2/actors/<종류>_<번호>.twca)
| 묶음 | 원본 파일 수 | 원본 바이트(크기 참고, 묶음 크기 아님) | 그중 폰 팩에 없는 원본 | 쓰는 곳 |
|---|---|---|---|---|
| npc_23968 | 21 | 965,303 | 0 | summon [오림의 흔적][근거리 동료 소환] 버그베어 |
| npc_23969 | 30 | 1,247,772 | 0 | summon [오림의 흔적][근거리 동료 소환] 데스나이트 |
| npc_23970 | 24 | 1,582,604 | 0 | summon [오림의 흔적][근거리 동료 소환] 데몬 |
| npc_23971 | 41 | 7,058,451 | 0 | summon [오림의 흔적][근거리 동료 소환] 크라켄 |
| npc_23972 | 37 | 4,377,986 | 0 | summon [오림의 흔적][근거리 동료 소환] 드래곤 슬레이어 |
| npc_23973 | 37 | 3,407,292 | 0 | summon [오림의 흔적][근거리 동료 소환] 플래티넘 데스나이트 |
| npc_23974 | 19 | 601,535 | 0 | summon [오림의 흔적][원거리 동료 소환] 해골 궁수 |
| npc_23975 | 19 | 884,908 | 0 | summon [오림의 흔적][원거리 동료 소환] 다크 엘프 |
| npc_23976 | 17 | 898,959 | 0 | summon [오림의 흔적][원거리 동료 소환] 포노스 오크 궁수 |
| npc_23977 | 37 | 2,372,393 | 0 | summon [오림의 흔적][원거리 동료 소환] 헬바인 |
| npc_23978 | 37 | 3,116,475 | 0 | summon [오림의 흔적][원거리 동료 소환] 군단장 엑스터 |
| npc_23979 | 33 | 2,971,184 | 0 | summon [오림의 흔적][원거리 동료 소환] 도펠겡어 |
| npc_23980 | 24 | 1,141,208 | 0 | summon [오림의 흔적][마법 동료 소환] 서큐버스 |
| npc_23981 | 21 | 1,089,470 | 0 | summon [오림의 흔적][마법 동료 소환] 타락한 케레니스 |
| npc_23982 | 27 | 1,310,553 | 0 | summon [오림의 흔적][마법 동료 소환] 블랙 위자드 |
| npc_23983 | 33 | 2,058,197 | 0 | summon [오림의 흔적][마법 동료 소환] 지옥의 잭 오 랜턴 |
| npc_23984 | 58 | 11,729,926 | 0 | summon [오림의 흔적][마법 동료 소환] 하딘의 영혼 |
| npc_23985 | 38 | 3,814,860 | 0 | summon [오림의 흔적][마법 동료 소환] 플래티넘 바포메트 |
| npc_24000 | 25 | 3,733,552 | 0 | summon [오림의 흔적][시즌2] 자폭 골렘 - 일반 |
| npc_24001 | 50 | 5,948,171 | 0 | summon [오림의 흔적][시즌2] 자폭 골렘 - 신화 |
| npc_26137 | 22 | 1,319,823 | 0 | summon [오림의 흔적][시즌6] 공허 벌레 - 일반 |
| npc_26138 | 41 | 4,665,719 | 0 | summon [오림의 흔적][시즌6] 공허 포식자 - 신화 |
| npc_26837 | 45 | 20,684,136 | 0 | summon [오림의 흔적][시너지] 지배자 기르타스 (lv 0) |
| npc_23753 | 5 | 351,282 | 0 | orim npc 79152 [오림의 흔적][게렝의 집] 오림의 증표 상자 test=False |
| npc_23752 | 5 | 316,465 | 0 | orim npc 80222 [오림의 흔적][게렝의 집] 오팔 상자 test=False |
| npc_23923 | 12 | 310,461 | 0 | orim npc 79492 [오림의 흔적][글루딘 마을] 글루딘 경비대 (블루 창병)(일반) test=False |
| npc_16258 | 2 | 13,380 | 0 | orim npc 95431 [오림의 흔적][시즌9][공통] 마지막 상자 test=False |
| overlay_27326 | 5 | 392,326 | 0 | skill 파이어 월 |
| overlay_26939 | 4 | 678,720 | 4 | skill 아마겟돈 |
| overlay_15873 | 3 | 197,744 | 3 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_18953 | 8 | 694,422 | 8 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_19594 | 6 | 330,332 | 6 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_21131 | 3 | 359,940 | 0 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_21769 | 5 | 474,081 | 5 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_17806 | 3 | 351,065 | 3 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_23327 | 3 | 147,066 | 3 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_20641 | 8 | 548,462 | 8 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_20642 | 8 | 549,202 | 8 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_23459 | 5 | 494,417 | 5 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_27307 | 5 | 392,326 | 0 | 장판/폭발 연출 (동작 0과 3 둘 - 선택기가 거절해 안 구워짐) |
| overlay_176 | 2 | 43,710 | 2 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_22073 | 5 | 598,952 | 5 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_22586 | 6 | 389,306 | 6 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_23354 | 5 | 343,217 | 5 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_22721 | 8 | 600,839 | 8 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_13128 | 2 | 49,445 | 2 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_22229 | 10 | 1,801,396 | 10 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |
| overlay_26842 | 6 | 925,569 | 0 | 장판/폭발 연출 (동작 0과 3 둘 - 선택기가 거절해 안 구워짐) |
| overlay_21731 | 10 | 647,537 | 10 | 상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론) |

원본 뱅크에도 없어 구울 수 없음: npc_23590 (orim npc 79252 [오림의 흔적][말하는 섬 던전 2층] 주인 바포메트 (보스) test=False), npc_23965 (orim npc 80122 [오림의 흔적][파괴된 글루디오 던전 7층] 결박된 네크로맨서 (준보스) test=False), overlay_26845 (상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론)), overlay_26856 (상태/흡수 연출 (StatusEffectAttr 연결, 어떤 화면에서 보일지는 추론))

## 4. 투사체: loop=true 항목 없음 (묶음 머리글을 읽어 확인)
- overlay_15893: skill 파이어 볼 type11
- overlay_15843: skill 에너지 볼트 type1
- overlay_23276: skill 체인 라이트닝 type1
- overlay_23801: skill 라이트닝 type64
- overlay_1799: skill 윈드 커터 type11
- overlay_29092: skill 포커스 스트라이크 type1
- overlay_4696: summon-attack [오림의 흔적][마법 동료 소환] 서큐버스 type1
- overlay_10514: summon-attack [오림의 흔적][마법 동료 소환] 타락한 케레니스 type1
- overlay_3705: summon-attack [오림의 흔적][마법 동료 소환] 블랙 위자드 type1
- overlay_14249: summon-attack [오림의 흔적][마법 동료 소환] 지옥의 잭 오 랜턴 type1
- overlay_19335: summon-attack [오림의 흔적][마법 동료 소환] 하딘의 영혼 type1
- overlay_18526: summon-attack [오림의 흔적][마법 동료 소환] 플래티넘 바포메트 type1
- overlay_17968: summon-attack [오림의 흔적][시즌6] 공허 벌레 - 일반 type11

## 5. 폰에 있음 (확인)
스킬 카드 288행의 아이콘 전부(그림 73종), 클래스 아이콘(Atlas_Icon), 순위 아이콘 Com_Icn_Rank_1~3, ClassRank_*star_{white,world,master}, RankingBoard_*(images 팩), Buff_PVPBook, PVP북 장면 그림 전부, 랭킹 장면 그림(위 RankingBoard 4개 제외),
Img_Orim_Chapter01/02, Img_Orim_Character01_Kaspa, Hud_Cha_OrimKaspa, CutScene_OrimHero_* 6종(248x138), Cutscene_OrimBoss_Baphomet, complete_pack/original_ui.json(장면 배치 기록, 같은 sha256), 영웅 6종 몸과 구운 오림 몬스터.

## 6. 추론/미확인
- 폰에 실제로 설치된 상태는 보지 않았다. 게시된 팩 내용 기준.
- 필요 목록은 장면 참조 + 데이터표 AssetID 를 모은 것. 파티 오림·상점 묶음 그림·Cutscene_OrimBoss_Necro(표가 부르지 않음)는 뺐다.
- NickName_Orim·OrimSoul 을 언제 띄우는지, 상태 연출이 실제로 보이는지는 클라이언트 코드가 없어 추론.
- Set_T_Top_TracesOrim 은 원본 장면 자체가 없는 프레임(Hud_Btn_Atteck_01_01.png)을 부른다. 어느 팩에도 없다.
- 소리 파일은 세지 않았다.
