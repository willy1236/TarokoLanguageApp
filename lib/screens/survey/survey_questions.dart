// 回饋問卷的唯一資料定義：畫面、必填檢查與送出內容都只讀這裡，改字、改題只改
// 這個檔案。Apps Script 依收到的 id 自動建欄，不用跟著改。
//
// id 是試算表欄名：改措辭不換 id；題意實質改變才換新 id。
// SUS（sus_1～sus_10）的順序與正反向不可變，計分靠它。
// 選項代碼寫進試算表，改顯示文字不用換代碼。
// id 與代碼的格式受收件端限制，由 test/services/survey_questions_format_test.dart 檢查。

class SurveyItem {
  final String id;
  final String text;
  const SurveyItem(this.id, this.text);
}

class SurveySection {
  final String title;
  final List<SurveyItem> items;
  const SurveySection(this.title, this.items);
}

class SurveyOption {
  final String code;
  final String label;
  const SurveyOption(this.code, this.label);
}

class SurveyChoiceItem {
  final String id;
  final String text;
  final List<SurveyOption> options;
  const SurveyChoiceItem(this.id, this.text, this.options);
}

/// 問卷頁首的研究說明。
const surveyIntro =
    '本問卷去識別化，結果將用於改善 App 與學術研究（論文發表）。約需 3 分鐘，'
    '可自由決定是否填寫；送出即表示同意上述用途。';

const surveyScaleMin = 1;
const surveyScaleMax = 5;
const surveyScaleMinLabel = '非常不同意';
const surveyScaleMaxLabel = '非常同意';

const surveyLikertSections = <SurveySection>[
  // SUS（Brooke, 1996）
  SurveySection('使用感受', [
    SurveyItem('sus_1', '我想我會願意經常使用這個 App'),
    SurveyItem('sus_2', '我覺得這個 App 過於複雜'),
    SurveyItem('sus_3', '我覺得這個 App 很容易使用'),
    SurveyItem('sus_4', '我想我需要有人協助才能使用這個 App'),
    SurveyItem('sus_5', '我覺得這個 App 的各項功能整合得很好'),
    SurveyItem('sus_6', '我覺得這個 App 有太多不一致的地方'),
    SurveyItem('sus_7', '我想大部分的人能很快學會使用這個 App'),
    SurveyItem('sus_8', '我覺得這個 App 使用起來很不順手'),
    SurveyItem('sus_9', '使用這個 App 時我很有信心'),
    SurveyItem('sus_10', '我需要先學很多東西才能開始使用這個 App'),
  ]),
  // 知覺有用性（改寫自 TAM, Davis 1989）
  SurveySection('對你的幫助', [
    SurveyItem('pu_1', '使用這個 App 有助於我學習太魯閣族語'),
    SurveyItem('pu_2', '使用這個 App 讓我更認識太魯閣族文化'),
    SurveyItem('pu_3', '使用這個 App 讓我更願意和其他人交流族語與文化'),
    SurveyItem('pu_4', '整體而言，這個 App 對我是有用的'),
  ]),
  SurveySection('整體評價', [
    SurveyItem('sat_1', '整體而言，我對這個 App 感到滿意'),
    SurveyItem('rec_1', '我願意推薦這個 App 給其他人'),
  ]),
];

const _decline = SurveyOption('decline', '不願透露');

const surveyBackground = <SurveyChoiceItem>[
  SurveyChoiceItem('bg_age', '年齡層', [
    SurveyOption('under_18', '未滿 18 歲'),
    SurveyOption('18_24', '18–24'),
    SurveyOption('25_34', '25–34'),
    SurveyOption('35_44', '35–44'),
    SurveyOption('45_54', '45–54'),
    SurveyOption('55_up', '55 歲以上'),
    _decline,
  ]),
  SurveyChoiceItem('bg_truku', '是否為太魯閣族人', [
    SurveyOption('yes', '是'),
    SurveyOption('no', '否'),
    _decline,
  ]),
  SurveyChoiceItem('bg_language', '族語程度', [
    SurveyOption('none', '完全不會'),
    SurveyOption('words', '會一些單字'),
    SurveyOption('basic', '能簡單對話'),
    SurveyOption('fluent', '能流利溝通'),
    _decline,
  ]),
];
