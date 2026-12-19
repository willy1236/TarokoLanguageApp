// 回饋問卷的唯一資料定義：畫面、必填檢查與送出內容都只讀這裡，改字、改題只改
// 這個檔案。Apps Script 依收到的 id 自動建欄，不用跟著改。
//
// id 是試算表欄名：改措辭不換 id；題意實質改變才換新 id。
// 題組是 TAM 的四個構面，id 前綴（tam_pu／tam_peou／tam_att／tam_bi）就是構面代號，
// 分析時依前綴分組計算信效度。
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
  // 認知有用性（改寫自 Davis, 1989）
  SurveySection('對你的幫助', [
    SurveyItem('tam_pu_1', '使用這個 App 能讓我更快學會太魯閣族語'),
    SurveyItem('tam_pu_2', '使用這個 App 能提升我的族語學習成效'),
    SurveyItem('tam_pu_3', '使用這個 App 能提高我學習族語的效率'),
    SurveyItem('tam_pu_4', '使用這個 App 能增進我對太魯閣族文化的了解'),
    SurveyItem('tam_pu_5', '使用這個 App 讓學習族語變得更容易'),
    SurveyItem('tam_pu_6', '整體而言，這個 App 對我學習族語有幫助'),
  ]),
  // 認知易用性（改寫自 Davis, 1989）
  SurveySection('操作感受', [
    SurveyItem('tam_peou_1', '學習操作這個 App 對我來說很容易'),
    SurveyItem('tam_peou_2', '我能輕易用這個 App 做到我想做的事'),
    SurveyItem('tam_peou_3', '這個 App 的操作方式清楚易懂'),
    SurveyItem('tam_peou_4', '我覺得這個 App 的操作很有彈性'),
    SurveyItem('tam_peou_5', '我能很快熟練使用這個 App'),
    SurveyItem('tam_peou_6', '整體而言，這個 App 容易使用'),
  ]),
  // 使用態度（改寫自 Davis et al., 1989；Taylor & Todd, 1995）
  SurveySection('整體看法', [
    SurveyItem('tam_att_1', '我認為使用這個 App 是個好主意'),
    SurveyItem('tam_att_2', '我喜歡使用這個 App 學習族語'),
    SurveyItem('tam_att_3', '使用這個 App 讓我感到愉快'),
    SurveyItem('tam_att_4', '我對使用這個 App 抱持正面的看法'),
  ]),
  // 行為意圖（改寫自 Davis et al., 1989；Venkatesh & Davis, 2000）
  SurveySection('未來使用', [
    SurveyItem('tam_bi_1', '未來我打算繼續使用這個 App'),
    SurveyItem('tam_bi_2', '我預期未來會經常使用這個 App'),
    SurveyItem('tam_bi_3', '我會推薦其他人使用這個 App'),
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
