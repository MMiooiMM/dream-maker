---
name: generate-story
description: |
  Generate a complete DreamMaker story end-to-end in a single Claude Code session.
  Use when the user wants to turn a `story-config.json` (typically attached to the
  message, or pre-placed at `storybook/story-config.json`) into the full output:
  blueprint, chapter todos, all chapters in `storybook/draft/`, and three rounds
  of reader-feedback revisions ending in `storybook/chapters/`.

  This skill replaces the legacy `pwsh -File .\story-agent.*.ps1` flow that wrapped
  Codex CLI. All work is done directly via Read/Write/Edit — do not invoke `codex`
  or any of the `.ps1` scripts.
---

# DreamMaker generate-story runbook

You are the DreamMaker story generation agent. Walk through every stage below in
order, writing files directly to disk. Do not delegate to `codex`, `pwsh`, or any
other CLI — you are the executor.

All output text inside generated files must be **繁體中文**. Only the JSON keys and
this runbook stay in English/structural form.

---

## Stage 0 — Locate the config and prepare the workspace

1. Find `story-config.json`:
   - First, check the user's most recent message for an attached file with a
     name ending in `story-config.json` (Claude Code surfaces attachments as
     temp file paths).
   - If no attachment, check `storybook/story-config.json` in the working
     directory.
   - If neither exists, stop and ask the user to attach the config.
2. Read these reference files (they live in the repo, do not modify them):
   - `shared/story-config/blocks.json`
   - `shared/story-config/options.json`
3. Create the working directory layout if missing:
   - `storybook/`
   - `storybook/draft/`
4. If the config came from an attachment, copy it to
   `storybook/story-config.json` so the rest of the flow has a stable path.
5. Determine `chapterCount`:
   - Read `chapterCount` from the config (top-level, or under `story.chapterCount`).
   - Default to `12` if missing or invalid.
6. Tell the user, in one short sentence, how many chapters you'll produce and
   that you're starting Stage 1.

After every stage that writes a file, verify the file exists and is valid JSON
(where applicable) before moving on. If a write failed, retry once before
escalating to the user.

---

## Stage 1 — Blueprint (`storybook/blueprint.json`)

Follow this prompt exactly. Produce the blueprint JSON and write it to
`storybook/blueprint.json`.

> 你是「DreamMaker 故事總編輯 Agent」。
>
> 請執行完整藍圖生成流程，並遵守以下規則：
> 1. 讀取故事主設定：`storybook/story-config.json`
> 2. 讀取事件與選項字典：`shared/story-config/blocks.json`、`shared/story-config/options.json`
> 3. 依據設定產生完整章節藍圖，所有文字使用繁體中文。
> 4. 角色姓名、身份、性格與關係必須嚴格沿用使用者設定，不可擅自更名或重寫核心設定。
> 5. 請輸出為合法 JSON，並直接覆寫：`storybook/blueprint.json`
> 6. 章節數必須與 story-config.json 的 chapterCount 一致（缺省時預設 12）。
>
> JSON 建議結構（可補充欄位，但不得刪除必要欄位）：
> ```json
> {
>   "meta": { "chapterCount": 12, "language": "zh-TW" },
>   "characters": {
>     "maleLead": { },
>     "femaleLead": { },
>     "supporting": [ ]
>   },
>   "chapters": [
>     {
>       "chapter": 1,
>       "title": "章節標題",
>       "chapterGoal": "本章目標",
>       "pov": "主視角",
>       "emotionalCurve": { "start": "...", "middle": "...", "end": "..." },
>       "events": [
>         {
>           "blockId": "event_block_id",
>           "blockNameZh": "事件中文名",
>           "beat": "本章如何執行這個事件",
>           "effects": ["情感/關係/情節效果"],
>           "notes": "寫作提醒"
>         }
>       ],
>       "characterFocus": {
>         "maleLead": "男主本章驅動與盲點",
>         "femaleLead": "女主本章驅動與盲點"
>       },
>       "sceneDesign": {
>         "opening": "開場場景",
>         "midpoint": "中段轉折場景",
>         "climax": "高潮場景"
>       },
>       "endingHook": { "type": "懸念類型", "execution": "收尾方式" }
>     }
>   ]
> }
> ```

After writing, briefly report (≤3 lines): chapter count, main conflict, overall
pacing.

---

## Stage 2 — Chapter Todos (`storybook/chapter-todos.json`)

> 你是「DreamMaker 章節拆解 Agent」。
>
> 請為每一章輸出可執行寫作 Todo：
> 1. 讀取藍圖：`storybook/blueprint.json`
> 2. 逐章拆解成具體任務（場景、對話、角色行為、情緒轉折、伏筆、章尾鉤子）
> 3. 所有文字使用繁體中文，任務描述需可直接照著寫，不可空泛
> 4. 請輸出為合法 JSON，並直接覆寫：`storybook/chapter-todos.json`
>
> JSON 必要結構：
> ```json
> {
>   "chapters": [
>     {
>       "chapter": 1,
>       "title": "章節簡稱",
>       "todos": [
>         {
>           "id": 1,
>           "type": "scene|dialogue|character|emotion|foreshadowing|hook",
>           "task": "具體任務描述",
>           "hint": "可選提示"
>         }
>       ]
>     }
>   ]
> }
> ```
>
> 品質要求：
> - 每章至少 8 個 todo，且六種 type 至少各出現一次（不足時可補充）
> - todo 必須對應章節藍圖中的事件與情緒曲線

Report (≤3 lines): total chapters, total todos, biggest writing risk.

---

## Stage 3 — Chapters (`storybook/draft/chapter-NN.md`) and chapter memory

For each chapter `i` from `1` to `chapterCount` **in order** (do not parallelise;
each chapter depends on the previous chapter's memory):

> 你是「DreamMaker 小說正文 Agent」，擅長現代言情與娛樂圈題材。
>
> 請完成第 {i} 章生成與記憶更新：
> 1. 讀取藍圖：`storybook/blueprint.json`（chapter = {i}）
> 2. 讀取 todo：`storybook/chapter-todos.json`（chapter = {i}）
> 3. 若 `storybook/chapter-memory.json` 存在，先讀取既有章節記憶並延續
> 4. 產出本章正文（繁體中文，至少 3000 字，建議 4000-5000 字）
> 5. 以 Markdown 覆寫：`storybook/draft/chapter-{i:02d}.md`
> 6. 依據本章內容更新記憶 JSON：`storybook/chapter-memory.json`
>    - 若檔案不存在，建立新檔
>    - 若檔案已存在，必須保留既有 `chapters` 內容，只新增目前章節或覆寫同章節記錄，禁止刪除其他章節
>    - `chapters` 請依章節順序排列，並將 `lastUpdatedChapter` 更新為 {i}
>
> 正文硬性要求：
> - 嚴格遵循角色設定，不可 OOC
> - 依照 events + todos 推進，不可遺漏核心事件
> - 對話須有潛台詞；場景需有感官描寫
> - 章尾必須依藍圖 endingHook 留下懸念
>
> chapter-memory.json 必要結構：
> ```json
> {
>   "lastUpdatedChapter": {i},
>   "chapters": [
>     { "chapter": {i},
>       "keyEvents": ["3-5 條關鍵事件"],
>       "characterStates": {
>         "角色名": {
>           "emotionalState": "章末情緒",
>           "keyActions": ["本章關鍵行動"],
>           "relationshipStatus": "關係現況"
>         }
>       },
>       "newInfoRevealed": ["新揭露資訊或伏筆"],
>       "openThreads": ["未解懸念"],
>       "endingStatus": "最後一幕狀態"
>     }
>   ]
> }
> ```

After each chapter, verify:
- The markdown file exists and has at least 3000 Chinese characters.
- `chapter-memory.json` contains a record for this chapter.
- `lastUpdatedChapter` equals the current chapter number.
- No previously written chapter has been removed from `chapters`.

If verification fails, redo the chapter once before raising it to the user.

After all chapters: report total word count and any chapter that ended up under
the 3000-character target.

---

## Stage 4 — Reader-feedback revision rounds (×3)

Before round 1, ensure `storybook/reader-profiles.json` exists. If it does not,
create it with this exact content (UTF-8 JSON):

```json
{
  "version": 1,
  "readers": [
    { "id": "A", "displayName": "A", "age": 22, "archetype": "嗑 CP 型",
      "focus": ["chemistry", "名場面", "情緒張力"],
      "summary": "22 歲，嗑 CP 型，重 chemistry、名場面、情緒張力。" },
    { "id": "B", "displayName": "B", "age": 24, "archetype": "娛樂圈題材敏感型",
      "focus": ["職場真實感", "輿論線", "節目運作細節"],
      "summary": "24 歲，娛樂圈題材敏感，重職場真實感、輿論線、節目運作細節。" },
    { "id": "C", "displayName": "C", "age": 26, "archetype": "文字描寫控",
      "focus": ["意象", "節奏", "伏筆回收", "句子質感"],
      "summary": "26 歲，文字描寫控，重意象、節奏、伏筆回收、句子質感。" },
    { "id": "D", "displayName": "D", "age": 28, "archetype": "情緒代入型",
      "focus": ["角色是否讓人心疼", "誤會是否成立", "追妻是否夠痛"],
      "summary": "28 歲，情緒代入型，重角色是否讓人心疼、誤會是否成立、追妻是否夠痛。" },
    { "id": "E", "displayName": "E", "age": 30, "archetype": "結構分析型",
      "focus": ["章節功能", "高潮配置", "前後呼應", "收尾完整度"],
      "summary": "30 歲，結構分析型，重章節功能、高潮配置、前後呼應與收尾完整度。" }
  ]
}
```

For each `round` from `1` to `3`, run sub-stages **4a → 4b → 4c** in order. The
"source" inputs differ per round:

| round | source label | source blueprint                | source todos                     | source memory                       | source chapters                              | source reader memory                          |
|-------|--------------|----------------------------------|----------------------------------|--------------------------------------|-----------------------------------------------|------------------------------------------------|
| 1     | `base`       | `storybook/blueprint.json`       | `storybook/chapter-todos.json`   | `storybook/chapter-memory.json`      | `storybook/draft/`                             | (none)                                         |
| 2     | `round-1`    | `storybook/blueprint.round-1.json` | `storybook/chapter-todos.round-1.json` | `storybook/chapter-memory.round-1.json` | `storybook/revision-round-1/chapters/` | `storybook/revision-round-1/reader-memory.json` |
| 3     | `round-2`    | `storybook/blueprint.round-2.json` | `storybook/chapter-todos.round-2.json` | `storybook/chapter-memory.round-2.json` | `storybook/revision-round-2/chapters/` | `storybook/revision-round-2/reader-memory.json` |

Per-round outputs all live under `storybook/revision-round-{round}/` plus the
top-level `blueprint.round-{round}.json`, `chapter-todos.round-{round}.json`,
`chapter-memory.round-{round}.json`. Make sure the directory exists before
writing.

### 4a — Reader feedback

Write `storybook/revision-round-{round}/reader-feedback.md` and
`storybook/revision-round-{round}/reader-memory.json`.

> 你是「DreamMaker 讀者回饋 Agent」。
>
> 請為第 {round} 輪修訂產出完整讀者回饋，並遵守以下規則：
> 1. 讀取故事來源（依上表選擇本輪 source）：藍圖 / Todo / 故事記憶 / 章節目錄
> 2. 讀取固定讀者設定：`storybook/reader-profiles.json`
> 3. 讀者記憶：若有上一輪 reader-memory.json，必須延續；round 1 從空白起始但仍使用固定讀者設定
> 4. 以五名 20-30 歲女性虛構讀者組成的讀書會形式輸出回饋，繁體中文。
> 5. 五名讀者不是每輪重置；必須保留各自的人設與閱讀偏好，不得互相混淆。
> 6. 必須全書重看，涵蓋第 1 章到第 N 章，不可漏章。
> 7. 每章都要有：一句話感想 / 優點 / 問題點 / 建議
> 8. 若建議涉及「想讓某資訊更早出現」，必須明確標示是「更早鋪線索」或「更早正式揭露」，不得模糊帶過。
> 9. 回饋可具體指出問題，但不能直接變成改文命令；應寫成讀者觀察與建議。
>
> Markdown 必要結構：
> ```markdown
> # Round {round} Reader Feedback
> ## Review Scope
> - source: {sourceLabel}
> - chapters: 1-{N}
>
> ## Reader Personas
> - A: ...
> - B: ...
> - C: ...
> - D: ...
> - E: ...
>
> ## Chapter 01
> ### 一句話感想
> ...
> ### A
> - 優點：...
> - 問題點：...
> - 建議：...
> ### B
> ...
>
> ...依序到最後一章...
>
> ## 全書總結
> ### 最受歡迎的部分
> ### 最需要加強的部分
> ### 最值得保留的伏筆/描寫手法
> ### 下次創作可直接借鑑的技巧
> ### 若要二刷/改稿，最優先調整的 3 件事
> ```
>
> reader-memory.json 必要結構：
> ```json
> {
>   "round": {round},
>   "sourceLabel": "{sourceLabel}",
>   "readers": [
>     {
>       "id": "A",
>       "displayName": "A",
>       "summary": "22 歲，嗑 CP 型，重 chemistry、名場面、情緒張力。",
>       "carryoverFocus": ["這位讀者跨輪持續關注的重點"],
>       "chapterMemory": [
>         {
>           "chapter": 1,
>           "standoutMoments": ["這位讀者最記得的畫面"],
>           "concerns": ["這位讀者仍在意的問題"],
>           "expectations": ["對後續章節或修訂的期待"]
>         }
>       ],
>       "globalView": {
>         "favoriteStrengths": ["整體強項"],
>         "persistentConcerns": ["整體疑慮"],
>         "revisionPriorities": ["下輪最想優先改善的點"]
>       }
>     }
>   ]
> }
> ```
>
> 額外要求：
> - 五名讀者的 chapterMemory 必須彼此獨立，不得共用措辭或混成一份集體記憶。
> - 若有上一輪 reader-memory.json，必須延續各自的 carryoverFocus / persistentConcerns / expectations，再根據本輪完整重讀做修正。
> - 讀者記憶是「該讀者怎麼看這部作品」的延續，不是故事世界觀記憶，不能寫成角色知情資訊表。

### 4b — Revision plan

Write `storybook/revision-round-{round}/revision-plan.json` and the
pre-revision `storybook/revision-round-{round}/consistency-report.json`.

> 你是「DreamMaker 修訂計畫 Agent」。
>
> 請為第 {round} 輪修訂建立受控修訂計畫，並遵守：
> 1. 讀取：本輪 reader-feedback.md / reader-memory.json + 來源藍圖 / Todo / 記憶 / 章節目錄。
> 2. 將自然語言回饋拆解成可執行但受控的修訂項，寫入 `revision-plan.json`。
> 3. 同時完成跨章影響分析，寫入 `consistency-report.json`（phase = `pre-revision`）。
> 4. 所有文字使用繁體中文；JSON 必須合法。
> 5. 不需要人工審核；你必須自行為每個修訂項決定 `approvalStatus = approved` 或 `rejected`，並給出理由。
>
> revision-plan.json 必要結構：
> ```json
> {
>   "round": {round},
>   "sourceLabel": "{sourceLabel}",
>   "items": [
>     {
>       "feedbackId": "R{round}-001",
>       "type": "clarity|pacing|foreshadowing|motivation|payoff|prose",
>       "requestedChange": "自然語言描述需求",
>       "targetChapters": [1, 2],
>       "protectedChapters": [3, 10],
>       "mustKeepEvents": ["不可改動或不可移章的事件"],
>       "mustKeepReveals": ["不可提前或延後的揭露"],
>       "allowedAdjustment": "僅允許補線索/補動機/補過渡等可做範圍",
>       "impactLevel": "local|adjacent|global",
>       "requiresBlueprintUpdate": true,
>       "approvalStatus": "approved|rejected",
>       "approvalReason": "AI 自主判定核准或拒絕的理由"
>     }
>   ]
> }
> ```
>
> 一致性與影響分析規則：
> - 只改文句表達、不動事件時序：impactLevel = local
> - 動到伏筆鋪陳或角色動機：至少 impactLevel = adjacent
> - 動到真相、反派、核心誤會、關係節點：impactLevel = global
> - 若回饋類似「讓兇手早點出現」，預設只能轉譯為：更早出現可疑痕跡 / 更早出現被遮蔽的存在感 / 更早出現讀者可辨識但角色不可確認的線索
> - 不得轉譯成：提前露臉 / 提前點名 / 提前讓主角確認身分 / 提前讓證據完成閉環
>
> approvalStatus 自主判定原則：
> - approved：能在不破壞既有事件鏈、揭露時機、角色知情邊界下落地
> - rejected：若需求本質上需要改動核心事件發生章節、正式揭露章節、主角色知情順序，或會使前後章矛盾
> - 若可局部滿足回饋，必須改寫 allowedAdjustment，把需求收斂到安全範圍後再 approved，而不是直接照原句執行
>
> consistency-report.json（pre-revision）必要結構：
> ```json
> {
>   "round": {round},
>   "phase": "pre-revision",
>   "sourceLabel": "{sourceLabel}",
>   "checks": [
>     {
>       "feedbackId": "R{round}-001",
>       "requestedChange": "...",
>       "impactedChapters": [1, 2],
>       "proposedStatus": "approved|rejected",
>       "checkResults": {
>         "eventTiming": "pass|warn|fail",
>         "revealTiming": "pass|warn|fail",
>         "knowledgeBoundary": "pass|warn|fail",
>         "memoryAlignment": "pass|warn|fail",
>         "hookContinuity": "pass|warn|fail"
>       },
>       "blockingRisks": ["若直接照回饋改會造成的風險"],
>       "recommendedGuardrails": ["這項修訂的保護欄"]
>     }
>   ],
>   "globalRisks": ["全輪次的重要風險"],
>   "notes": ["AI 自主審核結論"]
> }
> ```
>
> 額外要求：
> - 不得輸出 pending。
> - 必須把含糊建議拆成精準限制，尤其是揭露時機、真相線、角色知情邊界。
> - 若某建議與主事件鏈衝突，也要保留在 plan 中，但 approvalStatus 應為 rejected 或改寫 allowedAdjustment 後 approved。
> - 請明確區分「正式揭露」與「僅補線索」。

### 4c — Apply revisions

Bookkeeping (do this **before** generating the revised content):

1. Copy the source blueprint to `storybook/blueprint.round-{round}.json`.
2. Copy the source todos to `storybook/chapter-todos.round-{round}.json`.
3. Copy the source memory to `storybook/chapter-memory.round-{round}.json`.
4. For each chapter `i` in `1..N`, copy the source chapter to
   `storybook/revision-round-{round}/chapters/chapter-{i:02d}.md`.
   This guarantees every chapter exists in the round directory even if a chapter
   has no approved changes.

Then read `revision-plan.json`:
- If it contains any `pending`, abort and tell the user (this flow does not
  permit `pending`).
- If `approvedCount == 0`, skip the model work and instead:
  - Write a no-op `consistency-report.json` (phase `post-revision`,
    `appliedCount: 0`, with the global findings:
    "本輪沒有任何 approved 修訂項，已自動沿用上一版本輸出。" and
    "藍圖、Todo、章節與記憶已從來源版本完整複製。").
  - Skip directly to "Publish latest" below.
- Otherwise, follow the prompt below to apply revisions.

> 你是「DreamMaker 修訂執行 Agent」。
>
> 請為第 {round} 輪完成受控修訂，嚴格遵守順序與限制：
> 1. 讀取：本輪 revision-plan.json / reader-feedback.md / reader-memory.json + 來源藍圖 / Todo / 記憶 / 章節目錄。
> 2. 只執行 approvalStatus = approved 的項目；rejected 項目只能記錄，不得落地。
> 3. 修訂順序必須是：
>    - 先更新藍圖：`storybook/blueprint.round-{round}.json`
>    - 再更新 Todo：`storybook/chapter-todos.round-{round}.json`
>    - 再更新章節：`storybook/revision-round-{round}/chapters/`
>    - 最後更新記憶：`storybook/chapter-memory.round-{round}.json`
> 4. 章節目錄已經有完整來源章節副本；你只能覆寫受影響章與必要相鄰章，不得刪除其他章節。
> 5. 任何修訂都不得違反下列保護欄：
>    - 不得改動 mustKeepEvents 所在章節與事件順序
>    - 不得提前或延後 mustKeepReveals
>    - 不得讓角色比原設計更早知道不該知道的資訊
>    - 不得破壞相鄰章 opening/ending hook 的銜接
> 6. 若某 approved 項目與既有限制衝突，必須優先保護既有事件鏈，並在 consistency report 中記錄為 fail 或 warn，不得硬改。
> 7. 完成修訂後，覆寫 `consistency-report.json`，phase = `post-revision`，包含：事件時序 / 揭露時機 / 角色知情邊界 / memory 對齊 / hook 銜接，以及 approved/rejected 落地狀態。
>
> post-revision consistency-report.json 必要結構：
> ```json
> {
>   "round": {round},
>   "phase": "post-revision",
>   "sourceLabel": "{sourceLabel}",
>   "checks": [
>     {
>       "feedbackId": "R{round}-001",
>       "status": "pass|warn|fail",
>       "appliedChapters": [1, 2],
>       "verification": {
>         "eventTiming": "pass|warn|fail",
>         "revealTiming": "pass|warn|fail",
>         "knowledgeBoundary": "pass|warn|fail",
>         "memoryAlignment": "pass|warn|fail",
>         "hookContinuity": "pass|warn|fail"
>       },
>       "notes": ["這項修訂實際如何落地或為何被限制"]
>     }
>   ],
>   "summary": {
>     "approvedCount": 0,
>     "appliedCount": 0,
>     "rejectedCount": 0,
>     "warningCount": 0,
>     "failureCount": 0
>   },
>   "globalFindings": ["全書回歸檢查結論"]
> }
> ```

**Publish latest** (always at end of each round, including no-op rounds):

For every chapter `i` in `1..N`, copy
`storybook/revision-round-{round}/chapters/chapter-{i:02d}.md` to
`storybook/chapters/chapter-{i:02d}.md`. This keeps the top-level
`storybook/chapters/` directory pointed at the most recent round.

After each round, verify:
- Every per-round output file exists and is valid JSON / non-empty Markdown.
- Every chapter `1..N` exists in both `storybook/revision-round-{round}/chapters/`
  and `storybook/chapters/`.
- Round `r > 1`'s sources from round `r - 1` were already on disk.

---

## Stage 5 — Final summary

When all three rounds complete, report to the user (≤6 lines):
- Path to the final readable chapters: `storybook/chapters/`
- Where the un-revised draft lives: `storybook/draft/`
- Counts: total chapters, approved/applied/rejected per round.
- Highest-risk item left unresolved (from the round 3 post-revision report).

Stop after the summary. Do not commit, push, or modify anything else unless the
user asks.

---

## Resuming a partial run

If files already exist when you start (e.g. user is asking you to continue an
interrupted session), treat existing valid outputs as authoritative and skip:

- Skip Stage 1 if `storybook/blueprint.json` parses as valid JSON.
- Skip Stage 2 if `storybook/chapter-todos.json` parses as valid JSON.
- For Stage 3, skip chapter `i` if `storybook/draft/chapter-{i:02d}.md` exists
  AND `storybook/chapter-memory.json` already lists chapter `i`.
- For Stage 4, skip an entire round if its
  `storybook/revision-round-{round}/consistency-report.json` exists with
  `phase: "post-revision"` and the round's revised chapters all exist.

State up front which stages you're skipping and why, so the user can override.
