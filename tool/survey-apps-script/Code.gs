// 回饋問卷收件端：綁定在 Google 試算表上的 Apps Script Web App。
// 部署步驟見同目錄 README.md。
//
// 欄名依收到的題目 id 自動建立，App 改題目時這裡不用動。
// 同一個 respondent_hash 只收第一次：一人一份，且雜湊不是身分驗證，
// 覆蓋會讓拿到雜湊的人改掉別人的資料。

var SHEET_NAME = 'responses';
var META_COLUMNS = ['respondent_hash', 'submitted_at', 'app_version', 'platform'];
var PLATFORMS = ['android', 'ios', 'web', 'windows', 'macos', 'linux'];
var ID_PATTERN = /^[a-z]+(_[a-z0-9]+)+$/;
var CODE_PATTERN = /^[a-z0-9_]{1,32}$/;
var MAX_COLUMNS = 100;
var MAX_COMMENT = 2000;
var MAX_BODY = 20000;

function doPost(e) {
  var row = parseRow_(e);
  if (!row) return reply_({ ok: false, error: 'invalid' });

  var lock = LockService.getScriptLock();
  lock.waitLock(20000);
  try {
    var result = append_(row);
    SpreadsheetApp.flush(); // 放鎖前寫完，下一個請求才查得到這個雜湊。
    return reply_(result);
  } finally {
    lock.releaseLock();
  }
}

/** 解析並檢查請求內容，回傳「欄名 → 值」；不合格回 null。 */
function parseRow_(e) {
  var data;
  try {
    var body = e.postData.contents;
    if (body.length > MAX_BODY) return null;
    data = JSON.parse(body);
  } catch (err) {
    return null;
  }
  if (!isObject_(data) || !isObject_(data.answers) || !isObject_(data.background)) return null;
  if (!/^[0-9a-f]{64}$/.test(data.respondent_hash)) return null;

  var row = {};
  for (var i = 0; i < META_COLUMNS.length; i++) {
    var meta = data[META_COLUMNS[i]];
    if (typeof meta !== 'string' || !meta || meta.length > 64) return null;
    row[META_COLUMNS[i]] = meta;
  }
  if (PLATFORMS.indexOf(row.platform) < 0) return null;
  if (!/^\d+(\.\d+)*(\+\d+)?$/.test(row.app_version)) return null;
  if (!/^\d{4}-\d{2}-\d{2}T[\d:.]+Z$/.test(row.submitted_at)) return null;

  var ids = Object.keys(data.answers);
  if (!ids.length) return null;
  for (var j = 0; j < ids.length; j++) {
    var score = data.answers[ids[j]];
    if (ids[j] in row || !ID_PATTERN.test(ids[j]) || [1, 2, 3, 4, 5].indexOf(score) < 0) return null;
    row[ids[j]] = score;
  }
  var bg = Object.keys(data.background);
  for (var k = 0; k < bg.length; k++) {
    var code = data.background[bg[k]];
    if (bg[k] in row || !ID_PATTERN.test(bg[k]) || typeof code !== 'string' || !CODE_PATTERN.test(code)) return null;
    row[bg[k]] = code;
  }

  var comment = data.comment === undefined ? '' : data.comment;
  if (typeof comment !== 'string' || comment.length > MAX_COMMENT) return null;
  row.comment = comment;
  return row;
}

function append_(row) {
  var book = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = book.getSheetByName(SHEET_NAME) || book.insertSheet(SHEET_NAME);
  var lastRow = sheet.getLastRow();
  var headers = lastRow ? sheet.getRange(1, 1, 1, sheet.getLastColumn()).getValues()[0] : [];

  if (lastRow > 1) {
    // 用欄名找，研究者插欄或搬欄後仍比對得到。欄名不見就拒收，免得重複填答混進來。
    var hashColumn = headers.indexOf('respondent_hash') + 1;
    if (!hashColumn) return { ok: false, error: 'invalid' };
    var hashes = sheet.getRange(2, hashColumn, lastRow - 1, 1).getValues();
    for (var i = 0; i < hashes.length; i++) {
      if (hashes[i][0] === row.respondent_hash) return { ok: false, error: 'duplicate' };
    }
  }

  var known = headers.length;
  Object.keys(row).forEach(function (name) {
    if (headers.indexOf(name) < 0) headers.push(name);
  });
  if (headers.length > MAX_COLUMNS) return { ok: false, error: 'invalid' };
  var rowNumber = Math.max(lastRow, 1) + 1;
  // getRange 超出現有格線會丟例外（新分頁是 26 欄、1000 列），先擴充。
  if (headers.length > sheet.getMaxColumns()) {
    sheet.insertColumnsAfter(sheet.getMaxColumns(), headers.length - sheet.getMaxColumns());
  }
  if (rowNumber > sheet.getMaxRows()) {
    sheet.insertRowsAfter(sheet.getMaxRows(), 100);
  }
  if (headers.length > known) {
    sheet.getRange(1, 1, 1, headers.length).setValues([headers]);
  }

  var values = headers.map(function (name) {
    return row[name] === undefined ? '' : safeCell_(row[name]);
  });
  // 文字格設成純文字格式，避免「18_24」、版號、時間被試算表自動改寫；分數仍是數字。
  values.forEach(function (value, i) {
    sheet.getRange(rowNumber, i + 1, 1, 1).setNumberFormat(typeof value === 'number' ? '0' : '@');
  });
  sheet.getRange(rowNumber, 1, 1, values.length).setValues([values]);
  return { ok: true };
}

/** 開頭像公式的文字加上單引號，試算表與匯出的 CSV 才不會執行它。 */
function safeCell_(value) {
  return typeof value === 'string' && /^\s*[=+\-@]|^[\t\r\n]/.test(value) ? "'" + value : value;
}

function isObject_(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function reply_(result) {
  return ContentService.createTextOutput(JSON.stringify(result)).setMimeType(
    ContentService.MimeType.JSON,
  );
}
