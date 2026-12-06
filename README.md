# bubble-viewer

把 Android 上 **bubble**（艺人与粉丝的私信 App）的聊天记录抓成结构化数据，在网页里按手机 App 的样子读，并自动翻译。

Originally built to read a K-pop artist's bubble messages without knowing Korean:
scrape the UI tree with `adb uiautomator`, dedupe, translate, serve a phone-shaped page,
push an incremental digest by mail.

## 它长什么样

- 单页 HTML，尺寸/布局照着气泡 App 做的（头像、ARTIST 徽标、日期分隔、引用块、订阅天数）
- 每条消息下面可以展开中文译文，也可以切全局「译 / 原」
- 记住「上次看到这里」，翻到哪儿算哪儿
- 支持图片 / 视频（下载原文件后挂到对应消息上）

## 流水线

```
手机(bubble App)
   │  adb uiautomator dump（只读 UI 树，不 OCR）
   ▼
parse_bubble2.js      解析成 "时间 | 原文"，按日期分段
   ▼
接档（merge_new.js）  去重、按 App 的日期分隔合并进 transcript
   ▼
build_data.js         生成 data.json（含译文表、媒体映射、订阅天数）
   ▼
publish.ps1           上传到静态服务器 + 调用 prefill.js 批量补译
   ▼
build_delta_report.js 只挑「上次邮件之后」的新消息（带几条上文）
   ▼
send (SMTP)           增量邮件
```

`bubble_delta.ps1` 负责「进房间 → 滚到底 → 抓当前窗口 → 和上次锚点比对」，
`bubble_sync.ps1` 依次跑三个房间并串起整条流水线。

## 目录

| 文件 | 作用 |
|---|---|
| `index.html` | 阅读器（单文件，无依赖） |
| `build_data.js` | transcript → `data.json` |
| `merge_new.js` | 抓取结果 → transcript（去重） |
| `prefill.js` | 调本地模型服务补齐缺失译文 |
| `zh_server.js` | 极小的翻译 API（DeepSeek/OpenAI 兼容） |
| `publish.ps1` | 上传静态站 + 补译 |
| `build_report.js` / `build_delta_report.js` | 生成邮件正文（全量 / 增量） |
| `send_report.ps1` | SMTP 发信 |
| `scripts/bubble_delta.ps1` | 单房间增量抓取 |
| `scripts/bubble_sync.ps1` | 三房间 + 发布 + 邮件 |
| `scripts/parse_bubble2.js` | UI dump → 文本 |
| `scripts/backfill_scroll.ps1` | 小步回扫 + 相邻屏重叠校验（防漏段） |
| `scripts/crop_rows.ps1` | 按行坐标裁贴纸/图片 |
| `scripts/grab_photos2.ps1` | 点开图片 → 下载 → 拉回 |

## 跑起来（最小）

```bash
# 1) 抓一段（手机已开无线调试）
powershell -File scripts/bubble_delta.ps1 -Room sy -Config rooms.json \
  -StateFile state.json -Parser scripts/parse_bubble2.js

# 2) 合并 + 生成
node merge_new.js <workRoot> <notesDir>
node build_data.js

# 3) 本地看
python -m http.server 8901     # 打开 index.html
```

只需要 `adb`、`node`，没有别的依赖。

## 踩过的坑（代码里都留了防御）

- **`uiautomator dump` 必须加 `--compressed`**：动画背景会让普通 dump 超时
- **图片/视频行没有文本节点**：一行「空文本 + 高」才是媒体，靠相邻时间戳定位
- **`adb pull` 到 `%TEMP%` 可能被沙箱拒绝**：工作目录放项目内
- **PowerShell 5.1 按 ANSI 读无 BOM 的 `.ps1`**：脚本里不要写中文/韩文字面量，路径和文案都从 UTF-8 JSON 读
- **App 会白屏/弹广告**：启动前先 HOME 一次，检测到 `ContentsViewerActivity`、弹窗、编辑页就按返回
- **分页加载会跳过整页**：回扫用小步 + 相邻屏文本重叠校验，跳了要报出来
- **同一个 App 反复 `force-stop` 会渲染白屏**：能不杀就不杀，用 HOME + 重新启动

## 隐私

这个仓库**只有代码和示例数据**。
真实的聊天记录、图片、订阅天数、服务器地址、邮箱凭据都不在这里，也不会提交。

自己部署时注意：这些是**艺人发给你的私聊内容**，`bubble` 的服务条款对再分发有明确限制，
建议只做**个人阅读**用途，部署时加口令或放在内网。

## 许可

MIT

## 想先看看长什么样

```bash
cp data.sample.json data.json
cp rooms.sample.json rooms.json
python -m http.server 8901   # 打开 http://127.0.0.1:8901/
```

完整许可见 [LICENSE](LICENSE)。
