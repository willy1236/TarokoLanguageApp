// Code.gs 驗收測試：node --test tool/survey-apps-script/test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
const source = read('./Code.gs');
const fixture = Object.fromEntries(
  Object.entries(
    JSON.parse(read('../../test/fixtures/api_spec/survey_payload.json')),
  ).filter(([k]) => !k.startsWith('_')),
);

// 只提供任務卡列出的 Apps Script 方法。
// 公式模型：= + - @ 開頭的字串，寫入當下儲存格不是純文字格式('@')、
// 也沒有前置單引號時，就會被試算表當公式。
function load({ maxRows = 1000, maxColumns = 26 } = {}) {
  const sheets = new Map();
  const state = {
    locked: false,
    unlockedWrites: 0,
    unflushedReleases: 0,
    dirty: false,
    formulas: [],
  };

  function makeSheet() {
    const cells = new Map();
    const formats = new Map();
    let rowCount = maxRows;
    let columnCount = maxColumns;
    const last = (axis) =>
      Math.max(
        0,
        ...[...cells]
          .filter(([, v]) => v !== '')
          .map(([k]) => Number(k.split(',')[axis])),
      );
    return {
      getLastRow: () => last(0),
      getLastColumn: () => last(1),
      getMaxRows: () => rowCount,
      getMaxColumns: () => columnCount,
      // 只會在最後一列／欄之後擴充，既有儲存格不用搬。
      insertRowsAfter(after, howMany) {
        assert.ok(after >= 1 && after <= rowCount && howMany >= 1);
        assert.ok(after >= last(0), '不可插在資料中間');
        rowCount += howMany;
      },
      // 測試用：研究者在最左邊插一欄。
      prependColumn(name) {
        const shifted = [...cells].map(([k, v]) => {
          const [r, c] = k.split(',').map(Number);
          return [`${r},${c + 1}`, v];
        });
        cells.clear();
        shifted.forEach(([k, v]) => cells.set(k, v));
        cells.set('1,1', name);
        columnCount += 1;
      },
      insertColumnsAfter(after, howMany) {
        assert.ok(after >= 1 && after <= columnCount && howMany >= 1);
        assert.ok(after >= last(1), '不可插在資料中間');
        columnCount += howMany;
      },
      getRange(r, c, nr = 1, nc = 1) {
        assert.ok(r >= 1 && c >= 1 && nr >= 1 && nc >= 1, 'range 不合法');
        assert.ok(
          r + nr - 1 <= rowCount && c + nc - 1 <= columnCount,
          'range 超出格線',
        );
        const keys = Array.from({ length: nr }, (_, i) =>
          Array.from({ length: nc }, (_, j) => `${r + i},${c + j}`),
        );
        const range = {
          getValues: () =>
            keys.map((row) => row.map((k) => cells.get(k) ?? '')),
          setNumberFormat(format) {
            keys.flat().forEach((k) => formats.set(k, format));
            return range;
          },
          setValues(values) {
            assert.equal(values.length, nr, '列數不符');
            if (!state.locked) state.unlockedWrites++;
            state.dirty = true;
            values.forEach((row, i) => {
              assert.equal(row.length, nc, '欄數不符');
              row.forEach((value, j) => {
                const key = keys[i][j];
                if (typeof value === 'string' && value.startsWith("'")) {
                  value = value.slice(1);
                } else if (
                  typeof value === 'string' &&
                  /^[=+\-@]/.test(value) &&
                  formats.get(key) !== '@'
                ) {
                  state.formulas.push(value);
                }
                cells.set(key, value);
              });
            });
            return range;
          },
        };
        return range;
      },
    };
  }

  const context = vm.createContext({
    console,
    SpreadsheetApp: {
      flush: () => {
        state.dirty = false;
      },
      getActiveSpreadsheet: () => ({
        getSheetByName: (name) => sheets.get(name) ?? null,
        insertSheet(name) {
          assert.ok(!sheets.has(name), '分頁已存在');
          sheets.set(name, makeSheet());
          return sheets.get(name);
        },
      }),
    },
    LockService: {
      getScriptLock: () => ({
        waitLock: () => {
          state.locked = true;
        },
        releaseLock: () => {
          if (state.dirty) state.unflushedReleases++;
          state.locked = false;
        },
      }),
    },
    ContentService: {
      MimeType: { JSON: 'application/json' },
      createTextOutput: (text) => ({
        text,
        setMimeType(mime) {
          this.mime = mime;
          return this;
        },
      }),
    },
  });
  vm.runInContext(source, context);

  return {
    state,
    sheet: () => sheets.get('responses'),
    post(body) {
      const contents = typeof body === 'string' ? body : JSON.stringify(body);
      const output = context.doPost({ postData: { contents } });
      assert.equal(output.mime, 'application/json');
      assert.equal(state.locked, false, '鎖沒有釋放');
      return JSON.parse(output.text);
    },
    // 回 [欄名陣列, 每列一個 {欄名: 值}]
    table() {
      const sheet = sheets.get('responses');
      if (!sheet || sheet.getLastRow() === 0) return [[], []];
      const [header, ...rows] = sheet
        .getRange(1, 1, sheet.getLastRow(), sheet.getLastColumn())
        .getValues();
      return [
        header,
        rows.map((row) =>
          Object.fromEntries(header.map((name, i) => [name, row[i]])),
        ),
      ];
    },
  };
}

const hash = (c) => c.repeat(64);

test('given 樣本 payload when 送出 then 欄名是題目 id、寫入一列', () => {
  const script = load();
  assert.deepEqual(script.post(fixture), { ok: true });

  const [header, rows] = script.table();
  const { answers, background, ...meta } = fixture;
  const expected = { ...meta, ...answers, ...background };
  assert.deepEqual([...header].sort(), Object.keys(expected).sort());
  assert.equal(rows.length, 1);
  for (const [name, value] of Object.entries(expected)) {
    assert.equal(String(rows[0][name]), String(value), name);
  }
  assert.equal(script.state.unlockedWrites, 0, '寫入要在鎖內');
  assert.equal(script.state.unflushedReleases, 0, '釋放鎖前要 flush');
});

test('given 同一雜湊已送過 when 再送 then 回 duplicate，不新增也不覆蓋', () => {
  const script = load();
  script.post(fixture);
  const before = script.table();

  assert.deepEqual(
    script.post({ ...fixture, comment: '改掉', answers: { tam_pu_1: 5, new_1: 1 } }),
    { ok: false, error: 'duplicate' },
  );
  assert.deepEqual(script.table(), before);
});

test('given 研究者在最左邊插欄 when 同一雜湊再送 then 仍拒收', () => {
  const script = load();
  script.post(fixture);
  script.sheet().prependColumn('tam_pu_mean');

  assert.deepEqual(script.post(fixture), { ok: false, error: 'duplicate' });
  assert.equal(script.table()[1].length, 1);
  assert.deepEqual(
    script.post({ ...fixture, respondent_hash: hash('b') }),
    { ok: true },
  );
  assert.equal(script.table()[1][1].respondent_hash, hash('b'));
});

test('given 雜湊欄名被改掉 when 送出 then 拒收', () => {
  const script = load();
  script.post(fixture);
  script.sheet().getRange(1, 1, 1, 1).setValues([['hash']]);

  assert.deepEqual(script.post({ ...fixture, respondent_hash: hash('b') }), {
    ok: false,
    error: 'invalid',
  });
});

test('given 題目增刪 when 送出 then 新 id 加在右邊、缺的題目留空', () => {
  const script = load();
  script.post(fixture);
  const [oldHeader, [first]] = script.table();
  const { tam_pu_1: _removed, ...answers } = fixture.answers;

  assert.deepEqual(
    script.post({
      ...fixture,
      respondent_hash: hash('a'),
      answers: { new_1: 2, ...answers },
    }),
    { ok: true },
  );

  const [header, rows] = script.table();
  assert.deepEqual(header, [...oldHeader, 'new_1']);
  assert.deepEqual(rows[0], { ...first, new_1: '' });
  assert.equal(rows[1].tam_pu_1, '');
  assert.equal(Number(rows[1].new_1), 2);
  assert.equal(Number(rows[1].tam_pu_2), fixture.answers.tam_pu_2);
});

test('given 格線不夠 when 欄或列超出 then 先擴充再寫', () => {
  const script = load({ maxRows: 2 });
  const extra = { new_1: 1, new_2: 2, new_3: 3, new_4: 4, new_5: 5 };
  for (const c of ['a', 'b', 'c']) {
    assert.deepEqual(
      script.post({
        ...fixture,
        respondent_hash: hash(c),
        answers: { ...fixture.answers, ...extra },
      }),
      { ok: true },
    );
  }

  const [header, rows] = script.table();
  assert.ok(header.length > 26);
  assert.deepEqual(
    rows.map((r) => r.respondent_hash),
    [hash('a'), hash('b'), hash('c')],
  );
  assert.equal(Number(rows[2].new_5), 5);
});

test('given 各平台名稱 when 送出 then 收', () => {
  const script = load();
  ['android', 'ios', 'web', 'windows', 'macos', 'linux'].forEach(
    (platform, i) => {
      assert.deepEqual(
        script.post({ ...fixture, respondent_hash: hash(String(i)), platform }),
        { ok: true },
        platform,
      );
    },
  );
});

test('given 文字意見以 = + - @ 開頭 when 寫入 then 仍是原文字、不成公式', () => {
  const script = load();
  const comments = ['=1+1', '+886', '-很棒', '@SUM(A1)'];
  comments.forEach((comment, i) => {
    assert.deepEqual(
      script.post({ ...fixture, respondent_hash: hash(String(i)), comment }),
      { ok: true },
    );
  });

  assert.deepEqual(script.state.formulas, []);
  assert.deepEqual(script.table()[1].map((r) => r.comment), comments);
});

test('given 格式錯誤 when 送出 then 回 invalid 且不寫入', () => {
  const script = load();
  const answers = (extra) => ({ answers: { ...fixture.answers, ...extra } });
  const cases = {
    '非 JSON': 'not json',
    雜湊太短: { ...fixture, respondent_hash: 'abc' },
    雜湊非hex: { ...fixture, respondent_hash: hash('z') },
    分數0: { ...fixture, ...answers({ tam_pu_1: 0 }) },
    分數6: { ...fixture, ...answers({ tam_pu_1: 6 }) },
    分數非整數: { ...fixture, ...answers({ tam_pu_1: 2.5 }) },
    答案覆寫中繼欄: { ...fixture, ...answers({ respondent_hash: 3 }) },
    背景覆寫中繼欄: {
      ...fixture,
      background: { ...fixture.background, platform: 'ios' },
    },
    id格式: { ...fixture, ...answers({ '=HYPERLINK("x")': 3 }) },
    平台不在白名單: { ...fixture, platform: 'symbian' },
    版本格式: { ...fixture, app_version: '=1+1' },
    時間格式: { ...fixture, submitted_at: 'yesterday' },
    背景代碼格式: {
      ...fixture,
      background: { ...fixture.background, bg_age: '=1+1' },
    },
    文字過長: { ...fixture, comment: 'a'.repeat(2001) },
    欄數過多: {
      ...fixture,
      ...answers(
        Object.fromEntries(
          Array.from({ length: 1000 }, (_, i) => [`q_${i}`, 3]),
        ),
      ),
    },
  };
  for (const [name, body] of Object.entries(cases)) {
    assert.deepEqual(script.post(body), { ok: false, error: 'invalid' }, name);
    assert.equal(script.table()[1].length, 0, name);
  }
});

test('given 2000 字的文字意見 when 送出 then 收', () => {
  const script = load();
  assert.deepEqual(script.post({ ...fixture, comment: 'a'.repeat(2000) }), {
    ok: true,
  });
});
