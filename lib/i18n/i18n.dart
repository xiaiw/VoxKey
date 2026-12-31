// VoxKey 多语言支持（简体中文 / 繁體中文 / English / 日本語 / 한국어）
//
// 用法：
//   Text(t('sec.programs'))
//   Text(t('toast.added', {'n': '$added'}))
//
// 语言切换：I18n.setLang(AppLang.ja) 之后由 AppState.notifyListeners() 触发界面重建。

enum AppLang { zhCN, zhTW, en, ja, ko }

class I18n {
  static AppLang current = AppLang.zhCN;

  static const List<AppLang> supported = AppLang.values;

  static void setLang(AppLang lang) {
    current = lang;
  }

  static String codeOf(AppLang lang) {
    switch (lang) {
      case AppLang.zhCN:
        return 'zh_CN';
      case AppLang.zhTW:
        return 'zh_TW';
      case AppLang.en:
        return 'en';
      case AppLang.ja:
        return 'ja';
      case AppLang.ko:
        return 'ko';
    }
  }

  static AppLang fromCode(String? code) {
    switch ((code ?? '').trim().toLowerCase()) {
      case 'zh_cn':
      case 'zh-hans':
      case 'zh':
        return AppLang.zhCN;
      case 'zh_tw':
      case 'zh-tw':
      case 'zh_hk':
      case 'zh-hant':
        return AppLang.zhTW;
      case 'en':
      case 'en_us':
      case 'en-us':
        return AppLang.en;
      case 'ja':
      case 'ja_jp':
      case 'ja-jp':
        return AppLang.ja;
      case 'ko':
      case 'ko_kr':
      case 'ko-kr':
        return AppLang.ko;
      default:
        return AppLang.zhCN;
    }
  }

  /// 语言自身的显示名（始终用该语言书写，便于识别）
  static String nameOf(AppLang lang) {
    switch (lang) {
      case AppLang.zhCN:
        return '简体中文';
      case AppLang.zhTW:
        return '繁體中文';
      case AppLang.en:
        return 'English';
      case AppLang.ja:
        return '日本語';
      case AppLang.ko:
        return '한국어';
    }
  }
}

/// 取当前语言的文案；[args] 用于替换文案中的 {xxx} 占位符。
String t(String key, [Map<String, Object?>? args]) {
  final row = _table[key];
  final text = row == null ? key : row[I18n.current.index];
  if (args == null || args.isEmpty) {
    return text;
  }
  var out = text;
  args.forEach((k, v) {
    out = out.replaceAll('{$k}', '${v ?? ''}');
  });
  return out;
}

/// 顺序固定为：简体中文、繁體中文、English、日本語、한국어
const Map<String, List<String>> _table = <String, List<String>>{
  // ---------------- 顶部 ----------------
  'app.subtitle': [
    '单程序音量控制',
    '單程式音量控制',
    'Per-app volume control',
    'アプリ別音量コントロール',
    '앱별 볼륨 제어',
  ],
  'mode.1': [
    '模式 1 · 单键循环',
    '模式 1 · 單鍵循環',
    'Mode 1 · Single key',
    'モード 1 · 単キー',
    '모드 1 · 단일 키',
  ],
  'mode.2': [
    '模式 2 · 组合调节',
    '模式 2 · 組合調節',
    'Mode 2 · Key combos',
    'モード 2 · キー組み合わせ',
    '모드 2 · 조합 키',
  ],
  'header.applyDefault': [
    '应用默认键组',
    '套用預設鍵組',
    'Apply default keys',
    '既定のキーを適用',
    '기본 키 적용',
  ],
  'header.step': ['步长', '步長', 'Step', 'ステップ', '간격'],
  'settings.open': ['设置', '設定', 'Settings', '設定', '설정'],

  // ---------------- 区块标题 / 按钮 ----------------
  'sec.programs': [
    '已选程序',
    '已選程式',
    'Selected apps',
    '選択中のアプリ',
    '선택된 앱',
  ],
  'btn.clear': ['清空', '清空', 'Clear', 'クリア', '비우기'],
  'btn.detect': [
    '检测并选择',
    '偵測並選擇',
    'Detect apps',
    'アプリを検出',
    '앱 검색',
  ],
  'sec.keyboard': [
    '键盘布局',
    '鍵盤配置',
    'Keyboard layout',
    'キーボード配列',
    '키보드 배열',
  ],
  'btn.reprobe': [
    '重新检测占用',
    '重新偵測佔用',
    'Re-check conflicts',
    '競合を再確認',
    '점유 재확인',
  ],
  'btn.save': [
    '保存设置',
    '儲存設定',
    'Save settings',
    '設定を保存',
    '설정 저장',
  ],
  'save.ok': ['保存成功', '儲存成功', 'Saved', '保存しました', '저장했습니다'],
  'save.fail': [
    '保存失败：配置目录不可写',
    '儲存失敗：設定目錄不可寫',
    'Save failed: config folder is not writable',
    '保存に失敗：設定フォルダに書き込めません',
    '저장 실패: 설정 폴더에 쓸 수 없습니다',
  ],
  'btn.cancel': ['取消', '取消', 'Cancel', 'キャンセル', '취소'],
  'btn.ok': ['确定', '確定', 'OK', 'OK', '확인'],

  // ---------------- 空状态 ----------------
  'empty.title': [
    '还没有选择程序',
    '尚未選擇程式',
    'No apps selected yet',
    'アプリが未選択です',
    '아직 선택한 앱이 없습니다',
  ],
  'empty.hint': [
    '点击右上角「检测并选择」，最多挑两个程序（当前 {n}/2）',
    '點擊右上角「偵測並選擇」，最多挑兩個程式（目前 {n}/2）',
    'Click "Detect apps" at the top right, pick up to two apps (currently {n}/2)',
    '右上の「アプリを検出」から最大 2 個まで選べます（現在 {n}/2）',
    '우측 상단 "앱 검색"으로 최대 두 개까지 선택하세요 (현재 {n}/2)',
  ],

  // ---------------- 底部状态栏 ----------------
  'status.registered': [
    '已注册 {n} 个按键',
    '已註冊 {n} 個按鍵',
    '{n} keys registered',
    '{n} 個のキーを登録済み',
    '키 {n}개 등록됨',
  ],
  'status.missing': [
    '（计划 {plan} 个，{miss} 个未成功）',
    '（計畫 {plan} 個，{miss} 個未成功）',
    '({plan} planned, {miss} failed)',
    '（予定 {plan} 個、{miss} 個失敗）',
    '(계획 {plan}개, {miss}개 실패)',
  ],
  'status.taken': [
    '占用键 {n} 个',
    '佔用鍵 {n} 個',
    '{n} keys unavailable',
    '使用中のキー {n} 個',
    '점유된 키 {n}개',
  ],

  // ---------------- 提示语：程序区 ----------------
  'hint.m1.need2': [
    '模式 1 需要 2 个程序：先添加两个程序，再到下面键盘上点一个键',
    '模式 1 需要 2 個程式：先新增兩個程式，再到下方鍵盤上點一個鍵',
    'Mode 1 needs two apps: add two apps first, then click a key on the keyboard below',
    'モード 1 には 2 つのアプリが必要です：まず 2 つ追加し、下のキーボードでキーをクリックしてください',
    '모드 1에는 앱 2개가 필요합니다: 먼저 두 개를 추가한 뒤 아래 키보드에서 키를 클릭하세요',
  ],
  'hint.m1.ready': [
    '一个键管这两个程序：在下面键盘上点任意一个键即完成绑定。按下时切到另一个程序的窗口，并把两者的高低音预设互换',
    '一個鍵管這兩個程式：在下方鍵盤上點任意一個鍵即完成綁定。按下時切到另一個程式的視窗，並把兩者的高低音預設互換',
    'One key for both apps: click any key on the keyboard below to bind it. Pressing it switches to the other app window and swaps both volume presets',
    '1 つのキーで 2 つのアプリを操作：下のキーボードで任意のキーをクリックすると割り当てが完了します。押すと相手のアプリのウィンドウに切り替わり、2 つの音量プリセットが入れ替わります',
    '키 하나로 두 앱을 제어합니다: 아래 키보드에서 아무 키나 클릭하면 바인딩됩니다. 누르면 상대 앱 창으로 전환되고 두 앱의 볼륨 프리셋이 서로 바뀝니다',
  ],
  'hint.m2.empty': [
    '先点「检测并选择」添加两个程序，然后在键盘上给每个程序配三个键',
    '先點「偵測並選擇」新增兩個程式，然後在鍵盤上給每個程式配三個鍵',
    'First add two apps with "Detect apps", then assign three keys to each app on the keyboard',
    'まず「アプリを検出」で 2 つのアプリを追加し、キーボードでそれぞれに 3 つのキーを割り当てます',
    '먼저 "앱 검색"으로 앱 두 개를 추가한 뒤 키보드에서 각 앱에 키 세 개를 지정하세요',
  ],
  'hint.m2.step1': [
    '第一步：点选下面的一张程序卡片（选中后到键盘布局上点键）',
    '第一步：點選下方的一張程式卡片（選中後到鍵盤配置上點鍵）',
    'Step 1: click one of the app cards below (then click keys on the keyboard layout)',
    'ステップ 1：下のアプリカードを 1 つクリックします（その後キーボード配列でキーをクリック）',
    '1단계: 아래 앱 카드 하나를 클릭하세요 (그다음 키보드 배열에서 키를 클릭)',
  ],
  'hint.m2.fn': [
    '已选 {name}：第二步，在下面键盘上点一个功能键',
    '已選 {name}：第二步，在下方鍵盤上點一個功能鍵',
    'Selected {name}: step 2, click a function key on the keyboard below',
    '選択中 {name}：ステップ 2、下のキーボードで機能キーをクリック',
    '{name} 선택됨: 2단계, 아래 키보드에서 기능 키를 클릭하세요',
  ],
  'hint.m2.vol': [
    '已选 {name}：请依次选择音量加减键（先选的是减音键）',
    '已選 {name}：請依次選擇音量加減鍵（先選的是減音鍵）',
    'Selected {name}: now pick the volume keys in order (the first one is volume down)',
    '選択中 {name}：音量キーを順に選んでください（最初が音量ダウン）',
    '{name} 선택됨: 볼륨 키를 차례로 선택하세요 (먼저 고른 것이 볼륨 다운)',
  ],
  'hint.m2.done': [
    '已选 {name}：三个键已配好（{key} 功能键）；可点另一张卡片给另一个程序配键',
    '已選 {name}：三個鍵已配好（{key} 功能鍵）；可點另一張卡片給另一個程式配鍵',
    'Selected {name}: all three keys are set ({key} is the function key); click the other card to configure the other app',
    '選択中 {name}：3 つのキーを設定済み（{key} が機能キー）。もう一方のカードをクリックして他のアプリも設定できます',
    '{name} 선택됨: 키 세 개가 설정되었습니다 ({key} 기능 키). 다른 카드를 클릭해 다른 앱도 설정할 수 있습니다',
  ],

  // ---------------- 提示语：键盘区 ----------------
  'hint.kb.bound': [
    '当前切换键：{key}（再点这个键可解除）',
    '目前切換鍵：{key}（再點這個鍵可解除）',
    'Current switch key: {key} (click it again to unbind)',
    '現在の切替キー：{key}（もう一度クリックで解除）',
    '현재 전환 키: {key} (다시 클릭하면 해제)',
  ],
  'hint.kb.empty': [
    '在下面点一个键，这个键就成为两个程序之间的循环切换键',
    '在下方點一個鍵，這個鍵就成為兩個程式之間的循環切換鍵',
    'Click a key below to use it as the toggle key between the two apps',
    '下のキーをクリックすると、2 つのアプリを切り替えるキーになります',
    '아래에서 키를 클릭하면 두 앱을 전환하는 키가 됩니다',
  ],
  'hint.kb.select': [
    '先在左上程序区点选一张程序卡片',
    '先在左上程式區點選一張程式卡片',
    'First click an app card in the top-left area',
    'まず左上のアプリ領域でカードを 1 つクリックしてください',
    '먼저 좌측 상단 앱 영역에서 카드 하나를 클릭하세요',
  ],
  'hint.kb.fn': [
    '为 {name} 点一个功能键（任意字母键、数字键或功能键）',
    '為 {name} 點一個功能鍵（任意字母鍵、數字鍵或功能鍵）',
    'Pick a function key for {name} (any letter, number or function key)',
    '{name} の機能キーをクリック（任意の英字・数字・ファンクションキー）',
    '{name}의 기능 키를 클릭하세요 (영문, 숫자, 기능 키 모두 가능)',
  ],
  'hint.kb.vol': [
    '请依次选择音量加减键（先选的是减音键）',
    '請依次選擇音量加減鍵（先選的是減音鍵）',
    'Now pick the volume keys in order (the first one is volume down)',
    '音量キーを順に選んでください（最初が音量ダウン）',
    '볼륨 키를 차례로 선택하세요 (먼저 고른 것이 볼륨 다운)',
  ],
  'hint.kb.done': [
    '{fn} + {down} 减一档 · {fn} + {up} 加一档',
    '{fn} + {down} 減一檔 · {fn} + {up} 加一檔',
    '{fn} + {down} one step down · {fn} + {up} one step up',
    '{fn} + {down} で 1 段下げる · {fn} + {up} で 1 段上げる',
    '{fn} + {down} 한 단계 내리기 · {fn} + {up} 한 단계 올리기',
  ],

  // ---------------- 角色名 ----------------
  'role.fn': ['功能键', '功能鍵', 'Function key', '機能キー', '기능 키'],
  'role.down': [
    '减音键',
    '減音鍵',
    'Volume down key',
    '音量ダウンキー',
    '볼륨 다운 키',
  ],
  'role.up': [
    '加音键',
    '加音鍵',
    'Volume up key',
    '音量アップキー',
    '볼륨 업 키',
  ],

  // ---------------- Toast / 提示 ----------------
  'toast.m1.click': [
    '在下面键盘上点一个键，就能让这两个程序循环切换',
    '在下方鍵盤上點一個鍵，就能讓這兩個程式循環切換',
    'Click a key on the keyboard below to toggle between the two apps',
    '下のキーボードでキーをクリックすると、2 つのアプリを切り替えられます',
    '아래 키보드에서 키를 클릭하면 두 앱을 전환할 수 있습니다',
  ],
  'toast.m1.state': [
    '{name} 在高音侧；按一次键切窗口并互换高低音',
    '{name} 在高音側；按一次鍵切視窗並互換高低音',
    '{name} is on the high side; pressing the key switches windows and swaps the presets',
    '{name} が高音側です。キーを押すとウィンドウが切り替わり、高低が入れ替わります',
    '{name}이(가) 고음 쪽입니다. 키를 누르면 창이 전환되고 프리셋이 서로 바뀝니다',
  ],
  'toast.deselected': [
    '已取消选择 {name}',
    '已取消選擇 {name}',
    'Deselected {name}',
    '{name} の選択を解除しました',
    '{name} 선택을 해제했습니다',
  ],
  'toast.m2.pickFn': [
    '已选 {name}：请在下面键盘上点一个功能键',
    '已選 {name}：請在下方鍵盤上點一個功能鍵',
    'Selected {name}: click a function key on the keyboard below',
    '選択中 {name}：下のキーボードで機能キーをクリックしてください',
    '{name} 선택됨: 아래 키보드에서 기능 키를 클릭하세요',
  ],
  'toast.m2.pickVol': [
    '已选 {name}：请依次选择音量加减键（先选的是减音键）',
    '已選 {name}：請依次選擇音量加減鍵（先選的是減音鍵）',
    'Selected {name}: pick the volume keys in order (the first one is volume down)',
    '選択中 {name}：音量キーを順に選んでください（最初が音量ダウン）',
    '{name} 선택됨: 볼륨 키를 차례로 선택하세요 (먼저 고른 것이 볼륨 다운)',
  ],
  'toast.m2.done3': [
    '{name} 的三个键已配好，可换另一个程序继续',
    '{name} 的三個鍵已配好，可換另一個程式繼續',
    'All three keys for {name} are set; you can configure the other app now',
    '{name} の 3 つのキーを設定しました。もう一方のアプリも設定できます',
    '{name}의 키 세 개가 설정되었습니다. 다른 앱도 설정할 수 있습니다',
  ],
  'toast.m1.shared': [
    '模式 1 的键由两个程序共享：在下面键盘上点一个键即可绑定',
    '模式 1 的鍵由兩個程式共享：在下方鍵盤上點一個鍵即可綁定',
    'In mode 1 one key is shared by both apps: click a key on the keyboard below to bind it',
    'モード 1 では 1 つのキーを 2 つのアプリで共有します：下のキーボードでキーをクリックすると割り当てできます',
    '모드 1에서는 키 하나를 두 앱이 공유합니다: 아래 키보드에서 키를 클릭하면 바인딩됩니다',
  ],
  'toast.m2.pickRole': [
    '{name}：请在下面键盘上点一个{role}',
    '{name}：請在下方鍵盤上點一個{role}',
    '{name}: click a {role} on the keyboard below',
    '{name}：下のキーボードで{role}をクリックしてください',
    '{name}: 아래 키보드에서 {role}을(를) 클릭하세요',
  ],
  'toast.m2.pickRole2': [
    '{name}：请在下面键盘上点一个键作为{role}（前提是先有功能键）',
    '{name}：請在下方鍵盤上點一個鍵作為{role}（前提是先有功能鍵）',
    '{name}: click a key on the keyboard below as the {role} (the function key must exist first)',
    '{name}：下のキーボードで{role}にするキーをクリック（先に機能キーが必要）',
    '{name}: 아래 키보드에서 {role}(으)로 쓸 키를 클릭하세요 (먼저 기능 키가 필요합니다)',
  ],
  'toast.clear.fn': [
    '已解除 {name} 的功能键',
    '已解除 {name} 的功能鍵',
    'Cleared the function key of {name}',
    '{name} の機能キーを解除しました',
    '{name}의 기능 키를 해제했습니다',
  ],
  'toast.clear.vol': [
    '已解除 {name} 的{role}',
    '已解除 {name} 的{role}',
    'Cleared the {role} of {name}',
    '{name} の{role}を解除しました',
    '{name}의 {role}을(를) 해제했습니다',
  ],
  'toast.max2': [
    '最多只能选择两个程序，请先移除一个',
    '最多只能選擇兩個程式，請先移除一個',
    'Only two apps are allowed — remove one first',
    '選択できるのは 2 つのアプリまでです。先に 1 つ削除してください',
    '앱은 최대 두 개까지입니다. 먼저 하나를 제거하세요',
  ],
  'toast.clear.pair': [
    '已解除 {key} 的切换键',
    '已解除 {key} 的切換鍵',
    'Unbound the switch key {key}',
    '切替キー {key} を解除しました',
    '전환 키 {key}을(를) 해제했습니다',
  ],
  'toast.modifier.m1': [
    '{key} 是修饰键，模式 1 请选字母键、数字键或功能键',
    '{key} 是修飾鍵，模式 1 請選字母鍵、數字鍵或功能鍵',
    '{key} is a modifier key — in mode 1 use a letter, number or function key',
    '{key} は修飾キーです。モード 1 では英字・数字・ファンクションキーを選んでください',
    '{key}은(는) 보조 키입니다. 모드 1에서는 영문, 숫자, 기능 키를 사용하세요',
  ],
  'toast.occupied': [
    '{key} 已被系统或其它程序占用，不能绑定',
    '{key} 已被系統或其它程式佔用，不能綁定',
    '{key} is used by the system or another app and cannot be bound',
    '{key} はシステムまたは他のアプリが使用中のため割り当てできません',
    '{key}은(는) 시스템 또는 다른 앱이 사용 중이라 바인딩할 수 없습니다',
  ],
  'toast.need2': [
    '至少要有 2 个程序才能绑一个切换键（当前 {n} 个）',
    '至少要有 2 個程式才能綁一個切換鍵（目前 {n} 個）',
    'You need at least two apps to bind a switch key (currently {n})',
    '切替キーを割り当てるには 2 つ以上のアプリが必要です（現在 {n}）',
    '전환 키를 바인딩하려면 앱이 두 개 이상 필요합니다 (현재 {n}개)',
  ],
  'toast.pair.bound': [
    '{key} 已绑定：{a} ↔ {b}；按一下切窗口并把两者高低音互换',
    '{key} 已綁定：{a} ↔ {b}；按一下切視窗並把兩者高低音互換',
    '{key} bound: {a} ↔ {b}; pressing it switches windows and swaps both presets',
    '{key} を割り当てました：{a} ↔ {b}。押すとウィンドウが切り替わり高低が入れ替わります',
    '{key} 바인딩됨: {a} ↔ {b}. 누르면 창이 전환되고 두 프리셋이 서로 바뀝니다',
  ],
  'toast.selectCard': [
    '请先在左上程序区点选一张程序卡片',
    '請先在左上程式區點選一張程式卡片',
    'First click an app card in the top-left area',
    'まず左上のアプリ領域でカードを 1 つクリックしてください',
    '먼저 좌측 상단 앱 영역에서 카드 하나를 클릭하세요',
  ],
  'toast.clear.fnKey': [
    '已解除 {name} 的功能键 {key}',
    '已解除 {name} 的功能鍵 {key}',
    'Cleared the function key {key} of {name}',
    '{name} の機能キー {key} を解除しました',
    '{name}의 기능 키 {key}을(를) 해제했습니다',
  ],
  'toast.clear.downKey': [
    '已解除 {name} 的减音键 {key}',
    '已解除 {name} 的減音鍵 {key}',
    'Cleared the volume down key {key} of {name}',
    '{name} の音量ダウンキー {key} を解除しました',
    '{name}의 볼륨 다운 키 {key}을(를) 해제했습니다',
  ],
  'toast.clear.upKey': [
    '已解除 {name} 的加音键 {key}',
    '已解除 {name} 的加音鍵 {key}',
    'Cleared the volume up key {key} of {name}',
    '{name} の音量アップキー {key} を解除しました',
    '{name}의 볼륨 업 키 {key}을(를) 해제했습니다',
  ],
  'toast.modifier.m2': [
    '{key} 是修饰键，请选字母键、数字键或功能键',
    '{key} 是修飾鍵，請選字母鍵、數字鍵或功能鍵',
    '{key} is a modifier key — choose a letter, number or function key',
    '{key} は修飾キーです。英字・数字・ファンクションキーを選んでください',
    '{key}은(는) 보조 키입니다. 영문, 숫자, 기능 키를 선택하세요',
  ],
  'toast.bound.owner': [
    '{key} 已绑定：{owner}，请先解除',
    '{key} 已綁定：{owner}，請先解除',
    '{key} is already bound to {owner} — unbind it first',
    '{key} は {owner} に割り当て済みです。先に解除してください',
    '{key}은(는) {owner}에 이미 바인딩되어 있습니다. 먼저 해제하세요',
  ],
  'toast.fn.set': [
    '{key} 已设为 {name} 的功能键，请依次选择音量加减键（先选的是减音键）',
    '{key} 已設為 {name} 的功能鍵，請依次選擇音量加減鍵（先選的是減音鍵）',
    '{key} set as the function key for {name}; now pick the volume keys (the first one is volume down)',
    '{key} を {name} の機能キーに設定しました。続けて音量キーを順に選んでください（最初が音量ダウン）',
    '{key}을(를) {name}의 기능 키로 설정했습니다. 이어서 볼륨 키를 차례로 선택하세요 (먼저 고른 것이 볼륨 다운)',
  ],
  'toast.down.set': [
    '{key} 已设为减音键；请再点一个键作为加音键',
    '{key} 已設為減音鍵；請再點一個鍵作為加音鍵',
    '{key} set as volume down; now click another key for volume up',
    '{key} を音量ダウンに設定しました。続けて音量アップのキーをクリックしてください',
    '{key}을(를) 볼륨 다운으로 설정했습니다. 이제 볼륨 업 키를 클릭하세요',
  ],
  'toast.combo.done': [
    '已配好：{fn}+{down} 减一档；{fn}+{up} 加一档',
    '已配好：{fn}+{down} 減一檔；{fn}+{up} 加一檔',
    'Done: {fn}+{down} one step down; {fn}+{up} one step up',
    '設定完了：{fn}+{down} で 1 段下げる、{fn}+{up} で 1 段上げる',
    '설정 완료: {fn}+{down} 한 단계 내리기, {fn}+{up} 한 단계 올리기',
  ],
  'toast.m2.allset': [
    '{name} 的三个键已配好；要改绑请先点卡片上对应键旁的 × 清除',
    '{name} 的三個鍵已配好；要改綁請先點卡片上對應鍵旁的 × 清除',
    'All three keys for {name} are set; to rebind, clear the old key with × on its card first',
    '{name} の 3 つのキーを設定しました。変更するにはカードのキー横の × で先に解除してください',
    '{name}의 키 세 개가 설정되었습니다. 다시 지정하려면 카드에서 해당 키 옆의 ×로 먼저 해제하세요',
  ],
  'confirm.clearTitle': [
    '清空全部绑定',
    '清空全部綁定',
    'Clear all bindings',
    'すべての割り当てを削除',
    '모든 바인딩 비우기',
  ],
  'confirm.clearBody': [
    '将移除 {n} 个程序的绑定与全部热键，并注销全部已注册热键。此操作不可撤销。',
    '將移除 {n} 個程式的綁定與全部熱鍵，並註銷全部已註冊熱鍵。此操作不可復原。',
    'This removes the bindings of {n} app(s) and all hotkeys, and unregisters every registered hotkey. This cannot be undone.',
    '{n} 個のアプリの割り当てとすべてのホットキーを削除し、登録済みホットキーを解除します。この操作は取り消せません。',
    '{n}개 앱의 바인딩과 모든 단축키를 제거하고 등록된 단축키를 모두 해제합니다. 이 작업은 되돌릴 수 없습니다.',
  ],
  'toast.clearedAll': [
    '已清空全部绑定',
    '已清空全部綁定',
    'All bindings cleared',
    'すべての割り当てを削除しました',
    '모든 바인딩을 비웠습니다',
  ],
  'toast.applyDefault': [
    '已为 {n} 个程序应用默认键组',
    '已為 {n} 個程式套用預設鍵組',
    'Applied the default keys to {n} app(s)',
    '{n} 個のアプリに既定のキーを適用しました',
    '{n}개 앱에 기본 키를 적용했습니다',
  ],
  'toast.allConfigured': [
    '所有程序都已配置键组',
    '所有程式都已配置鍵組',
    'All apps already have keys configured',
    'すべてのアプリにキーが設定済みです',
    '모든 앱에 이미 키가 설정되어 있습니다',
  ],
  'toast.mode1': [
    '已切换到模式 1：一个键管两个程序，按一下切窗口并把两者高低预设互换',
    '已切換到模式 1：一個鍵管兩個程式，按一下切視窗並把兩者高低預設互換',
    'Switched to mode 1: one key controls both apps — it switches windows and swaps the presets',
    'モード 1 に切り替えました：1 つのキーで 2 つのアプリを操作し、押すとウィンドウが切り替わり高低が入れ替わります',
    '모드 1로 전환했습니다: 키 하나로 두 앱을 제어하며, 누르면 창이 전환되고 프리셋이 서로 바뀝니다',
  ],
  'toast.mode2': [
    '已切换到模式 2：点选程序卡片，再到键盘上点功能键、减音键、加音键（步长 {step}%）',
    '已切換到模式 2：點選程式卡片，再到鍵盤上點功能鍵、減音鍵、加音鍵（步長 {step}%）',
    'Switched to mode 2: click an app card, then click the function, down and up keys on the keyboard (step {step}%)',
    'モード 2 に切り替えました：アプリカードを選び、キーボードで機能キー・ダウンキー・アップキーをクリックします（ステップ {step}%）',
    '모드 2로 전환했습니다: 앱 카드를 선택한 뒤 키보드에서 기능 키, 다운 키, 업 키를 클릭하세요 (간격 {step}%)',
  ],
  'toast.refreshed': [
    '已刷新：检测到 {n} 个音频会话',
    '已重新整理：偵測到 {n} 個音訊工作階段',
    'Refreshed: {n} audio session(s) found',
    '更新しました：{n} 個のオーディオセッションを検出',
    '새로고침 완료: 오디오 세션 {n}개를 찾았습니다',
  ],
  'toast.alreadyBound': [
    '所选程序已在绑定列表中',
    '所選程式已在綁定清單中',
    'The selected app is already in the list',
    '選択したアプリはすでに一覧にあります',
    '선택한 앱은 이미 목록에 있습니다',
  ],
  'toast.addedMax': [
    '已添加 {n} 个程序；最多只能选择两个程序，请先移除一个',
    '已新增 {n} 個程式；最多只能選擇兩個程式，請先移除一個',
    'Added {n} app(s); only two apps are allowed — remove one first',
    '{n} 個のアプリを追加しました。選択できるのは 2 つまでです。先に 1 つ削除してください',
    '앱 {n}개를 추가했습니다. 앱은 최대 두 개까지입니다. 먼저 하나를 제거하세요',
  ],
  'toast.added': [
    '已添加 {n} 个程序',
    '已新增 {n} 個程式',
    'Added {n} app(s)',
    '{n} 個のアプリを追加しました',
    '앱 {n}개를 추가했습니다',
  ],
  'toast.preset.high': [
    '{name} 当前处于高音预设',
    '{name} 目前處於高音預設',
    '{name} is on the high preset',
    '{name} は高音プリセットです',
    '{name}은(는) 고음 프리셋 상태입니다',
  ],
  'toast.preset.low': [
    '{name} 当前处于低音预设',
    '{name} 目前處於低音預設',
    '{name} is on the low preset',
    '{name} は低音プリセットです',
    '{name}은(는) 저음 프리셋 상태입니다',
  ],
  'toast.volumeFail': [
    '{name} 音量设置失败（进程会话已失效）',
    '{name} 音量設定失敗（處理程序工作階段已失效）',
    'Failed to set the volume of {name} (audio session is gone)',
    '{name} の音量設定に失敗しました（オーディオセッションが無効）',
    '{name} 볼륨 설정 실패 (오디오 세션이 만료됨)',
  ],
  'toast.notRunning': [
    '{name} 当前未运行，仅记录数值',
    '{name} 目前未執行，僅記錄數值',
    '{name} is not running — only the value was recorded',
    '{name} は実行されていません。値のみ保存しました',
    '{name}이(가) 실행 중이 아닙니다. 값만 기록했습니다',
  ],
  'toast.resumed': [
    '{name} 已恢复播放',
    '{name} 已恢復播放',
    '{name} resumed playback',
    '{name} の再生を再開しました',
    '{name} 재생을 다시 시작했습니다',
  ],
  'toast.paused': [
    '{name} 已自动暂停播放',
    '{name} 已自動暫停播放',
    '{name} paused automatically',
    '{name} を自動で一時停止しました',
    '{name} 재생을 자동으로 일시정지했습니다',
  ],
  'toast.defaultCombos': [
    '已为 {n} 个程序应用默认键组',
    '已為 {n} 個程式套用預設鍵組',
    'Applied the default keys to {n} app(s)',
    '{n} 個のアプリに既定のキーを適用しました',
    '{n}개 앱에 기본 키를 적용했습니다',
  ],
  'label.fn': [
    '{name} 功能键',
    '{name} 功能鍵',
    '{name} function key',
    '{name} の機能キー',
    '{name} 기능 키',
  ],
  'label.down': [
    '{name} 减音键',
    '{name} 減音鍵',
    '{name} volume down key',
    '{name} の音量ダウンキー',
    '{name} 볼륨 다운 키',
  ],
  'label.up': [
    '{name} 加音键',
    '{name} 加音鍵',
    '{name} volume up key',
    '{name} の音量アップキー',
    '{name} 볼륨 업 키',
  ],
  'overlay.pausedNote': [
    '（已暂停播放 {name}）',
    '（已暫停播放 {name}）',
    '(paused {name})',
    '（{name} を一時停止）',
    '({name} 일시정지)',
  ],
  'overlay.resumedNote': [
    '（已恢复播放 {name}）',
    '（已恢復播放 {name}）',
    '(resumed {name})',
    '（{name} の再生を再開）',
    '({name} 재생 재개)',
  ],
  'overlay.primary': [
    '{name} 已置前 · 音量 {v}%',
    '{name} 已置前 · 音量 {v}%',
    '{name} brought to front · volume {v}%',
    '{name} を前面に表示 · 音量 {v}%',
    '{name} 앞으로 가져옴 · 볼륨 {v}%',
  ],
  'overlay.minimized': [
    '{name} 已最小化 · 音量 {v}%',
    '{name} 已最小化 · 音量 {v}%',
    '{name} minimized · volume {v}%',
    '{name} を最小化 · 音量 {v}%',
    '{name} 최소화됨 · 볼륨 {v}%',
  ],
  'overlay.volumeOnly': [
    '{name} 音量 {v}%',
    '{name} 音量 {v}%',
    '{name} volume {v}%',
    '{name} 音量 {v}%',
    '{name} 볼륨 {v}%',
  ],
  'toast.pairSwitched': [
    '{key} → 已切到 {name}：{a} 高音 {v1}% · {b} 低音 {v2}%',
    '{key} → 已切到 {name}：{a} 高音 {v1}% · {b} 低音 {v2}%',
    '{key} → switched to {name}: {a} high {v1}% · {b} low {v2}%',
    '{key} → {name} に切り替え：{a} 高音 {v1}% · {b} 低音 {v2}%',
    '{key} → {name}(으)로 전환: {a} 고음 {v1}% · {b} 저음 {v2}%',
  ],
  'toast.pairMissingApp': [
    '缺少绑定程序：请重新选择要管理的程序',
    '缺少綁定程式：請重新選擇要管理的程式',
    'A bound app is missing — please pick the app again',
    'バインドしたアプリが見つかりません。アプリを選び直してください',
    '바인딩된 앱이 없습니다. 앱을 다시 선택하세요',
  ],
  'toast.appGone': [
    '{name} 已退出 · 已解除绑定 · {kept} 音量已还原',
    '{name} 已結束 · 已解除綁定 · {kept} 音量已還原',
    '{name} has exited · unbound · {kept} volume restored',
    '{name} は終了しました · バインド解除 · {kept} の音量を戻しました',
    '{name} 종료됨 · 바인딩 해제 · {kept} 볼륨 복원됨',
  ],
  'toast.bothAppsGone': [
    '两个程序都已退出，绑定和按键已清除',
    '兩個程式都已結束，綁定和按鍵已清除',
    'Both apps have exited — binding and key cleared',
    '両方のアプリが終了しました。バインドとキーを解除しました',
    '두 앱 모두 종료되어 바인딩과 키를 해제했습니다',
  ],
  'toast.appUnbound': [
    '{name} 已退出 · 已解除绑定',
    '{name} 已結束 · 已解除綁定',
    '{name} has exited · unbound',
    '{name} は終了しました · バインド解除',
    '{name} 종료됨 · 바인딩 해제',
  ],
  'toast.volumeRestored': [
    '{name} 已重新启动 · 音量恢复到原来的 {v}%',
    '{name} 已重新啟動 · 音量還原到原本的 {v}%',
    '{name} reopened · volume back to {v}%',
    '{name} が再起動しました · 音量を元の {v}% に戻しました',
    '{name} 다시 실행됨 · 볼륨을 원래 {v}%로 되돌렸습니다',
  ],
  'overlay.pairMissingApp': [
    '缺少绑定程序',
    '缺少綁定程式',
    'A bound app is missing',
    'バインドしたアプリが見つかりません',
    '바인딩된 앱이 없습니다',
  ],
  'overlay.pairMissingHint': [
    '{key} 现在只剩一个程序 · 请重新选上另一个',
    '{key} 現在只剩一個程式 · 請重新選上另一個',
    '{key} has only one app left · pick the other one again',
    '{key} は残り 1 つのアプリのみ · もう一方を選び直してください',
    '{key}에 앱이 하나만 남았습니다 · 다른 앱을 다시 선택하세요',
  ],
  'toast.activateFail': [
    '（窗口切换失败，程序可能已最小化到托盘）',
    '（視窗切換失敗，程式可能已最小化到系統匣）',
    '(window switch failed — the app may be minimized to the tray)',
    '（ウィンドウ切替に失敗。アプリがトレイに最小化されている可能性があります）',
    '(창 전환 실패 — 앱이 트레이로 최소화되었을 수 있습니다)',
  ],
  'toast.switchFail': [
    '切换窗口失败：{name}',
    '切換視窗失敗：{name}',
    'Failed to switch window: {name}',
    'ウィンドウ切替に失敗：{name}',
    '창 전환 실패: {name}',
  ],
  'toast.switched': [
    '已切换到 {name}',
    '已切換到 {name}',
    'Switched to {name}',
    '{name} に切り替えました',
    '{name}(으)로 전환했습니다',
  ],
  'toast.presetHighVal': [
    '{name} → 高音预设 {v}%',
    '{name} → 高音預設 {v}%',
    '{name} → high preset {v}%',
    '{name} → 高音プリセット {v}%',
    '{name} → 고음 프리셋 {v}%',
  ],
  'toast.presetLowVal': [
    '{name} → 低音预设 {v}%',
    '{name} → 低音預設 {v}%',
    '{name} → low preset {v}%',
    '{name} → 低音プリセット {v}%',
    '{name} → 저음 프리셋 {v}%',
  ],
  'toast.presetToggle': [
    '{name} → {preset}预设',
    '{name} → {preset}預設',
    '{name} → {preset} preset',
    '{name} → {preset}プリセット',
    '{name} → {preset} 프리셋',
  ],
  'toast.hotkeyFail': [
    '{n} 个按键注册失败（可能被其它程序占用）',
    '{n} 個按鍵註冊失敗（可能被其它程式佔用）',
    '{n} key(s) failed to register (probably taken by another app)',
    '{n} 個のキーを登録できませんでした（他のアプリが使用中の可能性）',
    '키 {n}개 등록 실패 (다른 앱이 사용 중일 수 있습니다)',
  ],
  'toast.probeDone': [
    '占用探测完成：{n} 个单键、{m} 个组合键已不可用',
    '佔用偵測完成：{n} 個單鍵、{m} 個組合鍵已不可用',
    'Conflict check done: {n} single keys and {m} combos are unavailable',
    '競合チェック完了：単キー {n} 個、組み合わせ {m} 個が使用できません',
    '점유 확인 완료: 단일 키 {n}개, 조합 키 {m}개를 사용할 수 없습니다',
  ],

  // ---------------- 程序卡片 ----------------
  'card.remove': [
    '从列表移除',
    '從清單移除',
    'Remove from list',
    'リストから削除',
    '목록에서 제거',
  ],
  'card.running': [
    '运行中 · PID {pid}',
    '執行中 · PID {pid}',
    'Running · PID {pid}',
    '実行中 · PID {pid}',
    '실행 중 · PID {pid}',
  ],
  'card.notRunning': ['未运行', '未執行', 'Not running', '未実行', '실행 중 아님'],
  'card.actualVolume': [
    '实际音量 {v}%',
    '實際音量 {v}%',
    'Actual volume {v}%',
    '実際の音量 {v}%',
    '실제 볼륨 {v}%',
  ],
  'card.currentHigh': [
    '当前 {name} 处于高音预设',
    '目前 {name} 處於高音預設',
    '{name} is on the high preset',
    '{name} は高音プリセットです',
    '{name}은(는) 고음 프리셋 상태입니다',
  ],
  'card.currentLow': [
    '当前 {name} 处于低音预设',
    '目前 {name} 處於低音預設',
    '{name} is on the low preset',
    '{name} は低音プリセットです',
    '{name}은(는) 저음 프리셋 상태입니다',
  ],
  'card.highPreset': ['高音预设', '高音預設', 'High preset', '高音プリセット', '고음 프리셋'],
  'card.lowPreset': ['低音预设', '低音預設', 'Low preset', '低音プリセット', '저음 프리셋'],
  'card.fnCombo': [
    '按住功能键 {fn} 再按 {down} 减一档、{up} 加一档',
    '按住功能鍵 {fn} 再按 {down} 減一檔、{up} 加一檔',
    'Hold {fn} then press {down} to go down, {up} to go up',
    '機能キー {fn} を押しながら {down} で 1 段下げ、{up} で 1 段上げ',
    '기능 키 {fn}을(를) 누른 채 {down} 내리기, {up} 올리기',
  ],
  'card.fnHint': [
    '点选本卡片后，到键盘布局上点功能键、再点减音键和加音键',
    '點選本卡片後，到鍵盤配置上點功能鍵、再點減音鍵和加音鍵',
    'Select this card, then click the function key, volume down and volume up keys on the layout',
    'このカードを選び、キーボード配列で機能キー→音量ダウン→音量アップの順にクリックします',
    '이 카드를 선택한 뒤 키보드 배열에서 기능 키, 볼륨 다운, 볼륨 업 순서로 클릭하세요',
  ],
  'card.roleHasKey': [
    '{role}：{key}（点这里看绑定步骤）',
    '{role}：{key}（點這裡看綁定步驟）',
    '{role}: {key} (click to see how to bind)',
    '{role}：{key}（クリックで割り当て手順）',
    '{role}: {key} (클릭하면 바인딩 단계 보기)',
  ],
  'card.rolePick': [
    '到键盘布局点键绑定{role}',
    '到鍵盤配置點鍵綁定{role}',
    'Click a key on the layout to bind the {role}',
    'キーボード配列でクリックして{role}を割り当て',
    '키보드 배열에서 클릭해 {role} 바인딩',
  ],
  'card.bind': ['绑定', '綁定', 'Bind', '割り当て', '바인딩'],
  'card.autoPauseOn': [
    '低音 0% 自动暂停播放（SMTC）',
    '低音 0% 自動暫停播放（SMTC）',
    'Auto-pause at low 0% (SMTC)',
    '低音 0% で自動一時停止（SMTC）',
    '저음 0%에서 자동 일시정지 (SMTC)',
  ],
  'card.autoPauseOff': [
    '低音 0% 自动暂停播放（未开启）',
    '低音 0% 自動暫停播放（未開啟）',
    'Auto-pause at low 0% (off)',
    '低音 0% で自動一時停止（オフ）',
    '저음 0%에서 자동 일시정지 (꺼짐)',
  ],

  // ---------------- 键盘布局 ----------------
  'kbd.tipCombo': [
    '{key}（{combos} 已被占用）',
    '{key}（{combos} 已被佔用）',
    '{key} ({combos} is taken)',
    '{key}（{combos} は使用中）',
    '{key} ({combos} 사용 중)',
  ],
  'kbd.tipCombosOnly': [
    '{key} — {combos} 已被占用',
    '{key} — {combos} 已被佔用',
    '{key} — {combos} is taken',
    '{key} — {combos} は使用中',
    '{key} — {combos} 사용 중',
  ],
  'kbd.tipTaken': [
    '{key} — 已被系统或其它程序占用',
    '{key} — 已被系統或其它程式佔用',
    '{key} — used by the system or another app',
    '{key} — システムまたは他のアプリが使用中',
    '{key} — 시스템 또는 다른 앱이 사용 중',
  ],
  'legend.bound': [
    '本工具已绑定',
    '本工具已綁定',
    'Bound by VoxKey',
    'VoxKey が割り当て済み',
    'VoxKey 바인딩됨',
  ],
  'legend.taken': [
    '系统/其它程序占用',
    '系統/其它程式佔用',
    'Used by system/apps',
    'システム/他アプリが使用中',
    '시스템/다른 앱 사용 중',
  ],
  'legend.free': ['可用', '可用', 'Available', '使用可能', '사용 가능'],

  // ---------------- 程序选择对话框 ----------------
  'picker.title': [
    '检测到正在运行的程序',
    '偵測到正在執行的程式',
    'Running apps detected',
    '実行中のアプリ',
    '실행 중인 앱',
  ],
  'picker.count': ['{n} 个', '{n} 個', '{n}', '{n} 個', '{n}개'],
  'picker.recheck': ['重新检测', '重新偵測', 'Re-scan', '再スキャン', '다시 검색'],
  'picker.searchHint': [
    '搜索进程名，例如 apex、douyin',
    '搜尋處理程序名稱，例如 apex、douyin',
    'Search process name, e.g. apex, douyin',
    'プロセス名で検索（例：apex、douyin）',
    '프로세스 이름 검색 (예: apex, douyin)',
  ],
  'picker.filteredEmpty': [
    '已过滤 {n} 个系统进程\n没有检测到可绑定的用户软件\n请先打开目标程序的窗口后再试',
    '已過濾 {n} 個系統處理程序\n沒有偵測到可綁定的使用者軟體\n請先開啟目標程式的視窗後再試',
    'Filtered out {n} system process(es)\nNo user app found to bind\nOpen the target app window first and try again',
    'システムプロセス {n} 個を除外しました\n割り当て可能なアプリが見つかりません\n対象アプリのウィンドウを開いてから再試行してください',
    '시스템 프로세스 {n}개를 제외했습니다\n바인딩할 앱을 찾지 못했습니다\n대상 앱 창을 연 뒤 다시 시도하세요',
  ],
  'picker.empty': [
    '没有检测到正在运行的程序\n请先打开目标程序的窗口后再试',
    '沒有偵測到正在執行的程式\n請先開啟目標程式的視窗後再試',
    'No running app detected\nOpen the target app window first and try again',
    '実行中のアプリが見つかりません\n対象アプリのウィンドウを開いてから再試行してください',
    '실행 중인 앱을 찾지 못했습니다\n대상 앱 창을 연 뒤 다시 시도하세요',
  ],
  'picker.selected': [
    '已选择 {n} 个{extra}',
    '已選擇 {n} 個{extra}',
    'Selected: {n}{extra}',
    '選択中：{n} 個{extra}',
    '선택됨: {n}개{extra}',
  ],
  'picker.filteredExtra': [
    ' · 已过滤 {n} 个系统进程',
    ' · 已過濾 {n} 個系統處理程序',
    ' · {n} system process(es) filtered out',
    ' · システムプロセス {n} 個を除外',
    ' · 시스템 프로세스 {n}개 제외',
  ],
  'picker.bound': ['已在列表', '已在清單', 'Already added', '追加済み', '이미 추가됨'],
  'picker.bind': [
    '绑定 {n} 个程序',
    '綁定 {n} 個程式',
    'Bind {n} app(s)',
    '{n} 個のアプリを割り当て',
    '앱 {n}개 바인딩',
  ],
  'percent.pick': [
    '选择精确百分比',
    '選擇精確百分比',
    'Pick an exact percentage',
    '正確なパーセントを選択',
    '정확한 퍼센트 선택',
  ],

  // ---------------- 通用 / 模型 ----------------
  'common.notBound': ['未绑定', '未綁定', 'Not bound', '未割り当て', '바인딩 안 됨'],
  'common.noTwo': [
    '尚未选择两个程序',
    '尚未選擇兩個程式',
    'Two apps are not selected yet',
    '2 つのアプリが未選択です',
    '앱 두 개가 아직 선택되지 않았습니다',
  ],
  'audio.system': [
    '系统声音',
    '系統聲音',
    'System sounds',
    'システム音',
    '시스템 소리',
  ],
  'audio.muted': ['已静音', '已靜音', 'Muted', 'ミュート', '음소거됨'],
  'act.high': ['设为高音预设', '設為高音預設', 'Set high preset', '高音プリセットに設定', '고음 프리셋으로 설정'],
  'act.low': ['设为低音预设', '設為低音預設', 'Set low preset', '低音プリセットに設定', '저음 프리셋으로 설정'],
  'act.percent': [
    '设为指定百分比',
    '設為指定百分比',
    'Set to a specific percentage',
    '指定のパーセントに設定',
    '지정 퍼센트로 설정',
  ],
  'act.toggle': [
    '切换高低预设',
    '切換高低預設',
    'Toggle high/low preset',
    '高低プリセットを切り替え',
    '고음/저음 프리셋 전환',
  ],
  'act.focus': [
    '切换到该程序窗口',
    '切換到該程式視窗',
    'Focus that app window',
    'そのアプリのウィンドウに切り替え',
    '해당 앱 창으로 전환',
  ],
  'act.none': ['还没有动作', '還沒有動作', 'No action yet', 'アクションなし', '동작 없음'],

  // ---------------- 错误 ----------------
  'err.enumSessions': [
    '枚举音频会话失败：{err}',
    '列舉音訊工作階段失敗：{err}',
    'Failed to enumerate audio sessions: {err}',
    'オーディオセッションの取得に失敗：{err}',
    '오디오 세션 열거 실패: {err}',
  ],
  'err.enumProcesses': [
    '枚举正在运行的程序失败：{err}',
    '列舉正在執行的程式失敗：{err}',
    'Failed to enumerate running apps: {err}',
    '実行中アプリの取得に失敗：{err}',
    '실행 중인 앱 열거 실패: {err}',
  ],
  'err.nativeMissing': [
    '原生层未加载（请在 Windows 桌面端运行）',
    '原生層未載入（請在 Windows 桌面端執行）',
    'Native layer not loaded (run on Windows desktop)',
    'ネイティブ層が読み込まれていません（Windows デスクトップで実行してください）',
    '네이티브 계층이 로드되지 않았습니다 (Windows 데스크톱에서 실행하세요)',
  ],

  // ---------------- 设置区 ----------------
  'settings.title': ['设置', '設定', 'Settings', '設定', '설정'],
  'settings.groupLang': ['界面语言', '介面語言', 'Interface language', '表示言語', '인터페이스 언어'],
  'settings.langDesc': [
    '切换后立即生效，并写入配置文件',
    '切換後立即生效，並寫入設定檔',
    'Takes effect immediately and is saved to the config file',
    '切り替えるとすぐに反映され、設定ファイルに保存されます',
    '변경하면 즉시 적용되고 설정 파일에 저장됩니다',
  ],
  'settings.groupGeneral': ['常规', '一般', 'General', '一般', '일반'],
  'settings.autostart': ['开机自启', '開機自啟', 'Start with Windows', 'Windows 起動時に開始', 'Windows 시작 시 실행'],
  'settings.autostartDesc': [
    '登录 Windows 后自动启动 VoxKey（写入当前用户注册表 Run 项）',
    '登入 Windows 後自動啟動 VoxKey（寫入目前使用者登錄 Run 項目）',
    'Launch VoxKey automatically after signing in to Windows (HKCU Run key)',
    'Windows サインイン後に VoxKey を自動起動します（HKCU の Run キーに書き込み）',
    'Windows 로그인 후 VoxKey를 자동 실행합니다 (HKCU Run 키에 기록)',
  ],
  'settings.autostartFail': [
    '设置开机自启失败',
    '設定開機自啟失敗',
    'Failed to change the auto-start setting',
    '自動起動の設定に失敗しました',
    '자동 시작 설정에 실패했습니다',
  ],
  'settings.groupAbout': ['关于', '關於', 'About', 'このアプリについて', '정보'],
  'settings.version': ['版本 {v}', '版本 {v}', 'Version {v}', 'バージョン {v}', '버전 {v}'],
  'settings.checkUpdate': ['检查更新', '檢查更新', 'Check for updates', 'アップデートを確認', '업데이트 확인'],
  'settings.checking': ['检查中…', '檢查中…', 'Checking…', '確認中…', '확인 중…'],
  'settings.upToDate': [
    '已是最新版本（{v}）',
    '已是最新版本（{v}）',
    'You are on the latest version ({v})',
    '最新バージョンです（{v}）',
    '최신 버전입니다 ({v})',
  ],
  'settings.newVersion': [
    '发现新版本 {v}',
    '發現新版本 {v}',
    'New version available: {v}',
    '新しいバージョン {v} があります',
    '새 버전 {v}이(가) 있습니다',
  ],
  'settings.openRelease': [
    '打开发布页',
    '開啟發佈頁面',
    'Open release page',
    'リリースページを開く',
    '릴리스 페이지 열기',
  ],
  'settings.noRepo': [
    '尚未配置更新仓库地址，暂时无法检查更新。\n请在 lib/services/update_service.dart 中填写 GitHub 仓库（owner/repo）后重新构建。',
    '尚未設定更新倉庫位址，暫時無法檢查更新。\n請在 lib/services/update_service.dart 中填寫 GitHub 倉庫（owner/repo）後重新建置。',
    'No update repository configured, so updates cannot be checked yet.\nSet the GitHub repository (owner/repo) in lib/services/update_service.dart and rebuild.',
    '更新リポジトリが未設定のため確認できません。\nlib/services/update_service.dart に GitHub リポジトリ（owner/repo）を設定して再ビルドしてください。',
    '업데이트 저장소가 설정되지 않아 확인할 수 없습니다.\nlib/services/update_service.dart에 GitHub 저장소(owner/repo)를 입력하고 다시 빌드하세요.',
  ],
  'settings.updateFail': [
    '检查更新失败：{err}',
    '檢查更新失敗：{err}',
    'Update check failed: {err}',
    'アップデート確認に失敗：{err}',
    '업데이트 확인 실패: {err}',
  ],
  'settings.close': ['关闭', '關閉', 'Close', '閉じる', '닫기'],

  // ---------------- 其它 ----------------
  'preset.high': ['高音', '高音', 'High', '高音', '고음'],
  'preset.low': ['低音', '低音', 'Low', '低音', '저음'],
  'otherProgram': [
    '另一个程序',
    '另一個程式',
    'the other app',
    'もう一方のアプリ',
    '다른 앱',
  ],
  'err.hotkeyTaken': [
    '热键被系统或其它程序占用',
    '熱鍵被系統或其它程式佔用',
    'Hotkey is used by the system or another app',
    'ホットキーがシステムまたは他のアプリに使用されています',
    '단축키가 시스템 또는 다른 앱에서 사용 중입니다',
  ],
};
