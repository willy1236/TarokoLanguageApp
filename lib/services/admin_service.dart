// 管理員後台的 API 呼叫。規格：Truku_backend 說明文件/API/內部管理.md。
//
// 所有端點都要 role == 'admin'，其他角色回 403 ADMIN_ONLY（由畫面端的
// handleAdminError 統一處理）。錯誤訊息原樣交給畫面顯示，這裡不改寫。
// 列表回 `(items, pageInfo)`：後端多數後台列表目前一次給齊（上限 100 筆），
// 沒有 page_info 時 [PageInfo.fromResponse] 視為沒有下一頁，之後後端補上分頁不必改前端。

import '../core/constants/api.dart';
import '../core/network/api_client.dart';
import '../models/admin_models.dart';
import '../models/admin_video_meta.dart';
import '../models/content_category.dart';
import '../models/millet_transaction.dart';
import '../models/page_info.dart';
import '../models/video_upload.dart';
import '../shared/utils/birth_date.dart';

typedef AdminPage<T> = ({List<T> items, PageInfo pageInfo});

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v');

class AdminService {
  static List<T> _list<T>(
    Map<String, dynamic> json,
    String key,
    T Function(Map<String, dynamic>) parse,
  ) => [
    for (final e in ApiClient.unwrapList(json, key))
      parse(e as Map<String, dynamic>),
  ];

  // ── 檢舉佇列（內部管理.md §8.1）──────────────────────────────

  static Future<AdminPage<AdminReport>> fetchReports({
    String status = 'pending',
    String? cursor,
  }) async {
    final json = await ApiClient.get(
      ApiConfig.adminForumReports,
      query: {
        'status': status,
        ...PageInfo.query(cursor: cursor),
      },
    );
    return (
      items: _list(json, 'reports', AdminReport.fromJson),
      pageInfo: PageInfo.fromResponse(json),
    );
  }

  /// 檢舉一審。[action] 為 `dismiss`（駁回）或 `action`（判定成立）；
  /// 個人檔案檢舉判定成立時可帶 [resetFields]（不帶＝後端預設三項全部）。
  static Future<AdminResolveResult> resolveReport(
    int id,
    String action, {
    List<String>? resetFields,
  }) async {
    final json = await ApiClient.post(ApiConfig.adminForumReportResolve(id), {
      'action': action,
      'reset_fields': ?resetFields,
    });
    return AdminResolveResult.fromJson(json);
  }

  // ── 違規區（內部管理.md §8.6～§8.7）──────────────────────────

  static Future<AdminPage<AdminCase>> fetchCases({
    String status = 'pending',
    String? cursor,
  }) async {
    final json = await ApiClient.get(
      ApiConfig.adminModerationCases,
      query: {
        'status': status,
        ...PageInfo.query(cursor: cursor),
      },
    );
    return (
      items: _list(json, 'cases', AdminCase.fromJson),
      pageInfo: PageInfo.fromResponse(json),
    );
  }

  // ── 直接處置（內部管理.md §8.3、§8.5、§8.5.1）──────────────────────
  //
  // 下架與重設都不當下記違規：內容隱藏並開案進違規區，等另一位管理員二審。
  // 理由必填（去空白後 1～500 字），這裡只去空白，長度由畫面先擋。

  static Future<AdminResolveResult> _removal(String path, String reason) async {
    final json = await ApiClient.post(path, {'reason': reason.trim()});
    return AdminResolveResult.fromJson(json);
  }

  static Future<AdminResolveResult> removePost(int id, String reason) =>
      _removal(ApiConfig.adminForumPostRemove(id), reason);

  static Future<AdminResolveResult> removeComment(int id, String reason) =>
      _removal(ApiConfig.adminForumCommentRemove(id), reason);

  static Future<AdminResolveResult> removeEvent(int id, String reason) =>
      _removal(ApiConfig.adminEventRemove(id), reason);

  /// 重設他人個人檔案。[fields] 為 [adminProfileFields] 的鍵；空集合＝後端預設三項全部。
  static Future<AdminResolveResult> resetProfile(
    int uid,
    String reason, {
    Set<String> fields = const {},
  }) async {
    final json = await ApiClient.post(ApiConfig.adminUserProfileReset(uid), {
      'reason': reason.trim(),
      if (fields.isNotEmpty) 'fields': fields.toList(),
    });
    return AdminResolveResult.fromJson(json);
  }

  /// 置頂／取消置頂論壇貼文，回傳更新後的 `is_pinned`。
  static Future<bool> pinPost(int id, {required bool pinned}) async {
    final json = await ApiClient.post(ApiConfig.adminForumPostPin(id), {
      'pinned': pinned,
    });
    return json['is_pinned'] == true;
  }

  /// 解鎖被鎖的帳號（誤判救援），[note] 選填。
  static Future<void> unlockUser(int uid, {String? note}) async {
    final trimmed = note?.trim();
    await ApiClient.post(ApiConfig.adminUserUnlock(uid), {
      if (trimmed != null && trimmed.isNotEmpty) 'admin_note': trimmed,
    });
  }

  // ── 使用者與角色（內部管理.md §8.9、§8.10）───────────────────────
  //
  // 後台端點只收 uid；手上只有好友碼時一律先經 [lookupUser] 轉換。

  /// 以好友碼查使用者（不分大小寫）。每次查詢後端都會記一筆操作紀錄。
  static Future<AdminUserLookup> lookupUser(String friendCode) async {
    final json = await ApiClient.get(
      ApiConfig.adminUsersLookup,
      query: {'friend_code': friendCode.trim()},
    );
    return AdminUserLookup.fromJson(json['user'] as Map<String, dynamic>);
  }

  /// 目前的管理員與活動發起人，管理員在前。
  static Future<List<AdminRoleUser>> fetchRoleUsers() async {
    final json = await ApiClient.get(ApiConfig.adminUsersRoles);
    return _list(json, 'users', AdminRoleUser.fromJson);
  }

  /// 變更角色，[reason] 必填 1～200 字（長度由畫面先擋）。
  static Future<AdminRoleChange> setRole(
    int uid,
    String role,
    String reason,
  ) async {
    final json = await ApiClient.patch(ApiConfig.adminUserRole(uid), {
      'role': role,
      'reason': reason.trim(),
    });
    return AdminRoleChange.fromJson(json);
  }

  /// 更正出生日期，[reason] 必填 1～500 字。更正後未滿 18 歲的人後端會移出隨機配對佇列。
  static Future<AdminBirthDateResult> updateBirthDate(
    int uid,
    DateTime birthDate,
    String reason,
  ) async {
    final json = await ApiClient.patch(ApiConfig.adminUserBirthDate(uid), {
      'birth_date': formatApiDate(birthDate),
      'reason': reason.trim(),
    });
    return AdminBirthDateResult.fromJson(json);
  }

  /// 更正族群／部落，整組覆寫。[reason] 必填 1～500 字。
  /// 原住民要給 [ethnicGroup] 與屬於該族群的 [tribeId]；非原住民只送身分與理由
  /// （後端會一併清空族群、部落、族語名）。
  static Future<AdminIdentityResult> updateIdentity(
    int uid, {
    required bool isIndigenous,
    String? ethnicGroup,
    int? tribeId,
    required String reason,
  }) async {
    final json = await ApiClient.patch(ApiConfig.adminUserIdentity(uid), {
      'is_indigenous': isIndigenous,
      if (isIndigenous) 'ethnic_group': ethnicGroup,
      if (isIndigenous) 'tribe_id': tribeId,
      'reason': reason.trim(),
    });
    return AdminIdentityResult.fromJson(json);
  }

  // ── 申訴（收件匣與申訴.md §4）──────────────────────────────

  /// [status] 為 `pending`（舊到新）／`accepted`／`rejected`（新到舊），上限 100 筆。
  static Future<List<AdminAppeal>> fetchAppeals({
    String status = 'pending',
  }) async {
    final json = await ApiClient.get(
      ApiConfig.adminAppeals,
      query: {'status': status},
    );
    return _list(json, 'appeals', AdminAppeal.fromJson);
  }

  /// 處理申訴。[decision] 為 `accept`（撤銷處置）或 `reject`（維持處置）；
  /// [reply] 是給申訴人看的回覆，必填 1～1000 字（長度由畫面先擋）。
  /// 處理的人不能是當事人，也不能是這個案件的開案者或複審者。
  static Future<AdminAppealResult> resolveAppeal(
    int id,
    String decision,
    String reply,
  ) async {
    final json = await ApiClient.post(ApiConfig.adminAppealResolve(id), {
      'decision': decision,
      'reply': reply.trim(),
    });
    return AdminAppealResult.fromJson(json);
  }

  // ── 官方公告（收件匣與申訴.md §5）────────────────────────────

  /// 公告圖片的大小上限（後端限制）。
  static const int announcementImageMaxBytes = 5 * 1024 * 1024;

  /// 最近 50 則已發布的公告。
  static Future<List<AdminAnnouncement>> fetchAnnouncements() async {
    final json = await ApiClient.get(ApiConfig.adminAnnouncements);
    return _list(json, 'announcements', AdminAnnouncement.fromJson);
  }

  /// 發公告給所有正常與被鎖帳號，發出後收不回。
  /// [imageBytes] 是已壓成 JPEG 的圖片（選填）；[push] 為 false 時只進收件匣。
  static Future<AdminAnnouncementResult> createAnnouncement({
    required String title,
    required String body,
    List<int>? imageBytes,
    bool push = true,
  }) async {
    final json = await ApiClient.postMultipart(
      ApiConfig.adminAnnouncements,
      fields: {
        'title': title.trim(),
        'body': body.trim(),
        // 後端預設推播，只有不推播時才需要送。
        if (!push) 'push': 'false',
      },
      files: [
        if (imageBytes != null)
          MultipartFileData(
            field: 'image',
            bytes: imageBytes,
            filename: 'announcement.jpg',
            mimeType: 'image/jpeg',
          ),
      ],
    );
    return AdminAnnouncementResult.fromJson(json);
  }

  // ── 禁言（安全防護.md「後台端點」）────────────────────────────

  /// 目前有效（未翻案、未到期）的禁言。
  static Future<List<AdminMute>> fetchMutes() async {
    final json = await ApiClient.get(ApiConfig.adminMutes);
    return _list(json, 'mutes', AdminMute.fromJson);
  }

  /// 提前解除禁言；禁言尚未到期時後端會推播通知當事人。
  static Future<void> liftMute(int id) async {
    await ApiClient.post(ApiConfig.adminMuteLift(id));
  }

  // ── 髒話詞庫 ──────────────────────────────────────────────────

  static Future<List<AdminBannedWord>> fetchBannedWords() async {
    final json = await ApiClient.get(ApiConfig.adminBannedWords);
    return _list(json, 'words', AdminBannedWord.fromJson);
  }

  /// 新增一個詞（後端轉小寫、正規化）。回傳 `created`：false 代表詞庫已有，沒有變動。
  static Future<bool> addBannedWord(String word) async {
    final json = await ApiClient.post(ApiConfig.adminBannedWords, {
      'word': word.trim(),
    });
    return json['created'] != false;
  }

  static Future<void> deleteBannedWord(int id) async {
    await ApiClient.delete(ApiConfig.adminBannedWord(id));
  }

  // ── 題目錯誤回報（內部管理.md §7）──────────────────────────────

  /// [status] 為空字串或 null 代表全部；後端排序待處理優先、其次新到舊。
  static Future<AdminPage<AdminQuestionReport>> fetchQuestionReports({
    String? status,
    String? cursor,
  }) async {
    final json = await ApiClient.get(
      ApiConfig.adminQuestionReports,
      query: {
        if (status != null && status.isNotEmpty) 'status': status,
        ...PageInfo.query(cursor: cursor),
      },
    );
    return (
      items: _list(json, 'reports', AdminQuestionReport.fromJson),
      pageInfo: PageInfo.fromResponse(json),
    );
  }

  /// 標記處理進度：`pending`／`reviewed`／`resolved`。
  static Future<void> updateQuestionReport(int id, String status) async {
    await ApiClient.patch(ApiConfig.adminQuestionReport(id), {
      'status': status,
    });
  }

  // ── 影片管理（內部管理.md §6.2）──────────────────────────────

  /// 後台影片列表，新的在前。[status]（processing／ready／failed／archived）、
  /// [source]（hls／youtube）為 null 或空字串代表全部；[q] 比對標題，
  /// 前後空白去掉後為空就不送（後端上限 80 字）。
  static Future<AdminPage<AdminVideo>> fetchVideos({
    String? status,
    String? source,
    String? q,
    String? cursor,
  }) async {
    final keyword = q?.trim() ?? '';
    final json = await ApiClient.get(
      ApiConfig.adminVideos,
      query: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (source != null && source.isNotEmpty) 'source': source,
        if (keyword.isNotEmpty) 'q': keyword,
        ...PageInfo.query(cursor: cursor),
      },
    );
    return (
      items: _list(json, 'videos', AdminVideo.fromJson),
      pageInfo: PageInfo.fromResponse(json),
    );
  }

  /// 貼上 YouTube 網址先預覽：標題、縮圖、能不能嵌入、是否已上架。
  /// 不是 YouTube 網址 400 INVALID_YOUTUBE_URL；私人或受限 422 YOUTUBE_UNAVAILABLE；
  /// 不存在 422 YOUTUBE_NOT_FOUND；YouTube 暫時查不到 502 YOUTUBE_CHECK_FAILED。
  static Future<AdminYouTubePreview> previewYouTube(String url) async {
    final json = await ApiClient.post(ApiConfig.adminVideoYouTubePreview, {
      'url': url,
    });
    return AdminYouTubePreview.fromJson(json);
  }

  /// 上架 YouTube 影片，直接是「已上架」。[meta] 沒填標題時後端用 YouTube 的標題。
  /// 錯誤同 [previewYouTube]，另有已上架 409 VIDEO_EXISTS。
  static Future<AdminVideo> createYouTubeVideo(
    String url,
    AdminVideoMeta meta,
  ) async {
    final json = await ApiClient.post(ApiConfig.adminVideos, {
      'source': 'youtube',
      'url': url,
      ...meta.toJson(),
    });
    return AdminVideo.fromJson(json['video'] as Map<String, dynamic>);
  }

  /// 建立自家影片（影片是「處理中」），回傳影片與雲端上傳工作階段；之後由
  /// `ResumableUploader` 對 `session_url` 分段上傳，檔案不經過主服務。[meta] 的標題必填。
  /// 不是 mp4／mov 400 UNSUPPORTED_VIDEO_TYPE；超過 2GB 413 VIDEO_TOO_LARGE；
  /// 雲端工作階段建不起來 502 UPLOAD_SESSION_FAILED（整筆不寫入）。
  static Future<({AdminVideo video, UploadSession session})> createUploadVideo(
    UploadFileInfo file,
    AdminVideoMeta meta,
  ) async {
    final json = await ApiClient.post(ApiConfig.adminVideos, {
      'source': 'upload',
      ...file.toJson(),
      ...meta.toJson(),
    });
    return _uploadCreated(json);
  }

  /// 失敗（`failed`）的自家影片重新拿上傳網址：影片改回「處理中」，回傳影片與新的雲端上傳工作階段，
  /// 標題、分類等資訊不變。不是失敗的自家影片 409 VIDEO_NOT_FAILED；不存在 404 VIDEO_NOT_FOUND；
  /// 檔案錯誤同 [createUploadVideo]；工作階段建不起來 502 UPLOAD_SESSION_FAILED（影片維持失敗）。
  static Future<({AdminVideo video, UploadSession session})> retryVideo(
    int id,
    UploadFileInfo file,
  ) async {
    final json = await ApiClient.post(
      ApiConfig.adminVideoRetry(id),
      file.toJson(),
    );
    return _uploadCreated(json);
  }

  /// 建立、重新上傳共用的回應 `{ video, upload }`。
  static ({AdminVideo video, UploadSession session}) _uploadCreated(
    Map<String, dynamic> json,
  ) => (
    video: AdminVideo.fromJson(json['video'] as Map<String, dynamic>),
    session: UploadSession.fromJson(json['upload'] as Map<String, dynamic>),
  );

  /// 修改影片的標題、說明、分類、部落，回傳修改後的影片。[fields] 只放有改的欄位
  /// （`title`／`description`／`category`／`tribe_id`／`license_until`），說明、部落、授權到期日清除傳
  /// null 值；`license_until` 只限 YouTube 影片（自家影片 400）；
  /// 不能是空的（後端回 400）。不存在 404 VIDEO_NOT_FOUND；新分類後端會自動加進分類表。
  static Future<AdminVideo> updateVideo(
    int id,
    Map<String, Object?> fields,
  ) async {
    final json = await ApiClient.patch(ApiConfig.adminVideo(id), fields);
    return AdminVideo.fromJson(json['video'] as Map<String, dynamic>);
  }

  /// 下架影片（沒有 body），回傳檔案是否刪乾淨。自家影片連播放檔、母帶一起刪；
  /// YouTube 只改狀態，永遠是 true。false＝狀態已是下架但刪檔失敗，
  /// 再呼叫一次會重試刪檔（已下架的不改狀態、不重複記紀錄）。不存在 404 VIDEO_NOT_FOUND。
  static Future<bool> archiveVideo(int id) async {
    final json = await ApiClient.post(ApiConfig.adminVideoArchive(id));
    return json['files_deleted'] as bool? ?? false;
  }

  /// 把已下架的 YouTube 影片重新上架（沒有 body），回傳上架後的影片；已上架的再呼叫也成功。
  /// 沒有片長時後端會順便讀 YouTube，最多約 6 秒。其他影片 409 VIDEO_NOT_PUBLISHABLE；
  /// 授權已到期 409 VIDEO_LICENSE_EXPIRED（先用 [updateVideo] 改到期日）；不存在 404 VIDEO_NOT_FOUND。
  static Future<AdminVideo> publishVideo(int id) async {
    final json = await ApiClient.post(ApiConfig.adminVideoPublish(id));
    return AdminVideo.fromJson(json['video'] as Map<String, dynamic>);
  }

  // ── 小米幣查帳（內部管理.md §4、§5）唯讀，不寫操作紀錄 ─────────────────

  /// 任一使用者的小米幣明細，形狀同使用者自己的明細。
  static Future<MilletTransactionListResult> fetchMilletTransactions(
    int uid, {
    String? cursor,
  }) async {
    final json = await ApiClient.get(
      ApiConfig.adminMilletTransactions,
      query: {
        'uid': '$uid',
        ...PageInfo.query(cursor: cursor),
      },
    );
    return MilletTransactionListResult.fromJson(json);
  }

  /// 帳本加總是否等於目前餘額。
  static Future<AdminMilletReconcile> reconcileMillet(int uid) async {
    final json = await ApiClient.get(
      ApiConfig.adminMilletReconcile,
      query: {'uid': '$uid'},
    );
    return AdminMilletReconcile.fromJson(json);
  }

  // ── 文章（文章模組.md §5）─────────────────────────────────────
  //
  // 後端沒有列出草稿／已下架文章的端點，App 內只找得到已發布的文章。
  // 封面圖只收已在雲端儲存的 HTTPS 網址，沒有上傳。

  /// 建立文章，回傳新文章 id。[publish] 為 true 時一次建立並發布
  /// （`status: published`），不會留下發布失敗的孤兒草稿；false 存為草稿。
  static Future<int> createArticle({
    required String title,
    required String category,
    required String contentMd,
    String? summary,
    String? coverImageUrl,
    String? author,
    int? tribeId,
    required bool publish,
  }) async {
    String? blankToNull(String? v) =>
        v == null || v.trim().isEmpty ? null : v.trim();
    final json = await ApiClient.post(ApiConfig.adminArticles, {
      'title': title.trim(),
      'category': category,
      'content_md': contentMd,
      'summary': ?blankToNull(summary),
      'cover_image_url': ?blankToNull(coverImageUrl),
      'author': ?blankToNull(author),
      'tribe_id': ?tribeId,
      'status': publish ? 'published' : 'draft',
    });
    return _int(json['id']) ?? 0;
  }

  /// 編輯文章：只送有改的欄位（`title`／`summary`／`content_md`／
  /// `cover_image_url`／`category`／`tribe_id`），清空封面或摘要請傳 null 值。
  static Future<void> updateArticle(int id, Map<String, Object?> fields) async {
    await ApiClient.patch(ApiConfig.adminArticle(id), fields);
  }

  /// `draft`／`archived` → `published`（冪等）。
  static Future<void> publishArticle(int id) async {
    await ApiClient.post(ApiConfig.adminArticlePublish(id));
  }

  static Future<void> archiveArticle(int id) async {
    await ApiClient.post(ApiConfig.adminArticleArchive(id));
  }

  // ── 分類管理（內部管理.md §6.1）──────────────────────────────
  //
  // `count` 算全部狀態（含草稿、下架、已結束）。新增與改名的回應都不能直接拿來更新
  // 清單：PATCH 回的分類沒有 count，畫面成功後一律重抓 [fetchCategories]。

  /// 某模組的全部分類，照後端排序。
  static Future<List<ContentCategory>> fetchCategories(CategoryModule m) async {
    final json = await ApiClient.get(ApiConfig.adminCategories(m.name));
    return _list(json, 'categories', ContentCategory.fromJson);
  }

  /// 新增分類，`value` 由後端設成 [label]。[sortOrder] 不填由後端給預設值。
  /// [color] 是 `#RRGGBB`，只有活動分類能帶（文章、影音帶了回 400）；null 不送＝App 預設色。
  /// 與既有分類同名回 409 `CATEGORY_EXISTS`。
  static Future<ContentCategory> createCategory(
    CategoryModule m,
    String label, {
    int? sortOrder,
    String? color,
  }) async {
    final json = await ApiClient.post(ApiConfig.adminCategories(m.name), {
      'label': label.trim(),
      'sort_order': ?sortOrder,
      'color': ?color,
    });
    return ContentCategory.fromJson(json['category'] as Map<String, dynamic>);
  }

  /// 改顯示名稱、排序或顏色，`value` 不變；null 的欄位不送＝不變。
  /// 顏色只有活動分類能改：[color] 設成該 `#RRGGBB`，[clearColor] 送 `color: null`
  /// 清除（App 改用預設色），兩者不可同時給。
  /// [value] 可能是中文或含 `/`，放進路徑前先編碼。
  /// 改成別的分類的名稱回 409 `CATEGORY_EXISTS`，分類不存在回 404 `CATEGORY_NOT_FOUND`。
  static Future<void> updateCategory(
    CategoryModule m,
    String value, {
    String? label,
    int? sortOrder,
    String? color,
    bool clearColor = false,
  }) async {
    assert(color == null || !clearColor, 'color 與 clearColor 不可同時給');
    await ApiClient.patch(
      '${ApiConfig.adminCategories(m.name)}/${Uri.encodeComponent(value)}',
      {
        'label': ?label?.trim(),
        'sort_order': ?sortOrder,
        if (clearColor) 'color': null else 'color': ?color,
      },
    );
  }

  // ── 條款（同意條款.md §3）─────────────────────────────────────

  /// 發布新版條款，回傳後端自動遞增後的版本號。發布後所有使用者下次都要重新同意。
  static Future<int> publishTerms(
    String docType,
    String title,
    String contentMd,
  ) async {
    final json = await ApiClient.post(ApiConfig.adminTerms, {
      'doc_type': docType,
      'title': title.trim(),
      'content_md': contentMd.trim(),
    });
    return _int(json['version']) ?? 0;
  }

  /// 二次審核。[decision] 為 `confirm`（確認違規）或 `overturn`（撤銷）；
  /// [note] 選填、500 字內。須由開案以外的另一位管理員操作。
  static Future<AdminReviewResult> reviewCase(
    int id,
    String decision, {
    String? note,
  }) async {
    final trimmed = note?.trim();
    final json = await ApiClient.post(ApiConfig.adminModerationCaseReview(id), {
      'decision': decision,
      if (trimmed != null && trimmed.isNotEmpty) 'note': trimmed,
    });
    return AdminReviewResult.fromJson(json);
  }
}
