<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/illustrations/01-hero-en-dark.webp" />
  <img alt="NewBot screenshot: the sidebar lists a team of bots in groups; the main bot hands three jobs to different bots, and the island at the top shows a background task" src="./assets/illustrations/01-hero-en-light.webp" />
</picture>

---

<div align="center"><a name="readme-top"></a>

<img width="120" alt="NewBot icon" src="./build/icon-1024.png" />

# NewBot

**A team of AI assistants on your desktop: the main bot takes the work and hands it out, every other bot owns one job**

[![Release][release-shield]][release-link] [![License][license-shield]][license-link] ![Platform][platform-shield]

![][stars-shield] ![][issues-shield]

English · [简体中文](./README.zh-CN.md)

[Sponsors](#sponsors) · [Getting started](#getting-started) · [Features](#features) · [Security and privacy](#security-and-privacy) · [Known limitations](#known-limitations) · [Development](#development) · [Feedback](#feedback) · [License](#license)

</div>

NewBot is a desktop app that runs on your own computer. You keep a team of bots in the sidebar, each with one job. Hands-on work goes to background tasks, scheduled work runs as routines, a way of doing things that worked is saved as a flow, results can become mini apps you can tap, and every conclusion comes back to the chat.

---

## Sponsors

<table>
<tr>
<td width="210" align="center"><a href="https://hunyuan.tencent.com/"><picture><source media="(prefers-color-scheme: dark)" srcset="./docs/images/sponsors/hunyuan-dark.svg" /><img src="./docs/images/sponsors/hunyuan-light.svg" alt="Tencent Hunyuan" width="184" /></picture></a></td>
<td><a href="https://hunyuan.tencent.com/"><b>Tencent Hunyuan</b></a> is Tencent's in-house family of large models, with strong Chinese writing, reasoning over complex context and reliable task execution, covering text, image, video and 3D generation.</td>
</tr>
<tr>
<td width="210" align="center"><a href="https://klingai.com/"><picture><source media="(prefers-color-scheme: dark)" srcset="./docs/images/sponsors/kling-dark.svg" /><img src="./docs/images/sponsors/kling-light.svg" alt="Kling AI" width="184" /></picture></a></td>
<td><a href="https://klingai.com/"><b>Kling AI</b></a> is Kuaishou's AI creative platform, offering native 4K video generation, motion control, start and end frame control, image generation and more.</td>
</tr>
</table>

> Want to appear here? For sponsorship, contact [kz298@nau.edu](mailto:kz298@nau.edu?subject=NewBot%20Sponsorship)

---

## Getting started

### Download

Get it from [Releases][release-link]: the `.dmg` for macOS (`arm64` for Apple silicon, `x64` for Intel), `Setup.exe` for Windows (x64), the `.AppImage` for Linux (x64; run `chmod +x` on it first). Once installed, it checks for a new version at every launch and asks before downloading it; it restarts into the new version once it has downloaded. You can also check any time on the Updates page in the settings.

On a fresh install, the app walks you through setup. You can name the main bot, tell it what to call you, connect a model service (DeepSeek, for example, needs only an API key), then hire a few bots based on what you do.

### Upgrading from an earlier release

If you might need to return to `1.0.3`, use **Settings → Data → Export…** before updating and keep the exported folder separate. NewBot upgrades the database on first launch. Version `1.0.3` can't open the upgraded database or restore backups made after the upgrade.

We recommend updating from inside the app. NewBot uses the same app folder, chats, accounts and backups. Leave any existing data folders in place, even if their names still contain the space.

On Mac, the app has shipped as `NewBot.app` since `1.0.4`. In-app updates require no manual renaming.

To update manually, quit the old app with ⌘Q. If your only copy in Applications is `New Bot.app` with a space, rename it to `NewBot.app` first to avoid a second copy. Drag `NewBot.app` from the DMG into the same folder and choose Replace. If you have both copies, open the newly installed `NewBot.app`. If prompted, check both paths before deciding whether to move the old copy to the Trash.

#### Upgrading from Nengyong Bot

You can update directly from an installed beta to `1.0.0`. Open Updates in Settings, click **Check for updates**, then **Update now** when the release appears. Once you’re on a stable release, you’ll only get updates for newer stable releases.

Connect any drive that holds your data before updating. For a manual install, quit the old app completely first. On first launch, NewBot automatically migrates the default app folder from `~/.nengyongbot` to `~/.new-bot`. After verification, it keeps the original folder at `~/.new-bot.before-upgrade` for recovery. If both app folders already contain data, choose which one to open. The other stays untouched.

If you moved the data directory outside the app folder, it stays where you put it. NewBot creates `app.db` there and keeps the old database alongside it.

If you install from a Mac disk image, press ⌘Q to quit Nengyong Bot and open NewBot from Applications. After migration, NewBot can offer to move a verified copy of the old app in the same folder to the Trash. If you pinned the old icon, remove it from the Dock, then right-click NewBot and choose Options → Keep in Dock.

Keep the small file left at `~/.nengyongbot` after migration. It stops older versions from creating an empty database. If an older version reports that the folder already exists, quit it and open NewBot. If you set a custom app folder through an environment variable, use only NewBot to avoid writing to the old database.

### Run from source

Requires Node.js 24 or later.

```sh
git clone https://github.com/zhukunpenglinyutong/new-bot.git
cd new-bot
npm install
npm run app     # start the desktop app
npm run dev     # the interface only, in a browser, with demo data and no model needed
```

> [!TIP]
> To keep development data separate, run `NEW_BOT_HOME=/tmp/new-bot-dev npm run app`. An explicit app folder is upgraded in place. `NEW_BOT_HOME` takes precedence over the older `NENGYONGBOT_HOME` variable.

<div align="right"><a href="#readme-top">Back to top ↑</a></div>

## Features

### A team of bots, one job each

The main bot is the chief of staff. Give it a job and it splits the work among the right bots, or creates a new bot when you ask. Every bot has its own name, look, chat history and flows. In the sidebar you can group, pin and reorder them by dragging.

<details>
<summary>Details</summary>

- Type `@` in the message box to pick a bot from a menu. It is sent as `@name` and the bots recognize it by name. Bots mentioned in a reply show as avatar plus name; click one to open it.
- Press `↑` in an empty message box to recall this bot's previous user messages, and `↓` to move forward, back to the empty box. A repeated message comes back once, and multiline history switches only at the start or end of the text. Only text is recalled, ready to edit and send; old attachments and quotes are not restored.
- Messages you send while a bot is replying are queued. When the turn ends, the bot reads them together and replies once.
- Ask a bot to show a local image by giving it the path. Library images appear in replies automatically. Click one to enlarge it. For files outside the library, click **Choose a local image** on the desktop and select the file. This temporary preview stays on your computer and doesn’t send the image to the model or save it in the library. Supported formats include PNG, JPEG, GIF and WebP.
- Hover a message and click Reply to quote it. Press and hold a message to select several, then delete them, copy them or turn them into a share image.
- The black pill at the top of the chat is the island. It shows the bot and its level, switches to the task while one runs, and changes shape briefly when a task ends, another bot replies, a bot levels up or learns a new flow.

</details>

### Tasks and routines

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/illustrations/02-tasks-en-dark.webp" />
  <img alt="Screenshot: the island shows Release helper's running task; a hover card in the sidebar says Bug triage's task failed because GitHub did not respond; the panel's Activity tab lists the running task and the next routine" src="./assets/illustrations/02-tasks-en-light.webp" />
</picture>

Hands-on work (research, writing files, running commands) goes to a background task: one run with its own context, and the conclusion goes back to the chat that started it. Work on a schedule becomes a routine that runs on cron in a time zone. The panel's Activity tab lists running tasks and upcoming routines.

<details>
<summary>Details</summary>

- The dot at the corner of each avatar in the sidebar is the bot's status: a green spinner means working, three gray dots mean queued, a red exclamation mark means a task failed. Hover a bot for a card with the failure reason, the work in hand and its routines.
- The search box shows how many bots are working and how many failed; click a count to see only those bots.
- Tasks and routines can follow a flow and can use their own model.
- Limits such as steps per task and timeouts are under Settings · Limits, which shows up in debug mode.

</details>

### Flows

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/illustrations/03-flows-en-dark.webp" />
  <img alt="Screenshot: the user says to do it this way from now on, and Release helper replies that it saved the Release notes flow; the panel's Flows tab lists the two flows it has learned" src="./assets/illustrations/03-flows-en-light.webp" />
</picture>

When a job goes right, tell the bot to do it this way from now on. With your OK it saves how it did it as a flow: a name, when to use it, the steps and what to watch for. Every flow it has learned goes into its system prompt, and tasks and routines can be told to follow one. The panel's Flows tab lists them, and a flow mentioned in a reply opens with a click.

### Handing work to another bot

Try “From now on, assign issue closing after each release to Release helper and update both flows.” Name the receiving bot. If the bot asks a clarifying question, reply to that question. The receiving bot’s chat model uses your original request, the replies to those questions, its duties and relevant flows to draft changes. Review the changes on your computer. Both flows are saved together after approval. If the flow is ambiguous or either version has changed, both stay as they were.

For a one-time follow-up, try “After example/project v1.0.3 is published, have Release helper check issue #47.” Once you approve it, the desktop app checks the exact release tag in the public GitHub repository, usually every 15 minutes while running. It checks overdue items on restart. You can also choose a time or wait for a task to return a conclusion. Both bots show the record under Activity. In the original chat you can cancel a pending follow-up or review the result and confirm completion.

When you import data or restore a backup, follow-ups that were waiting for a trigger need your approval again. Check whether they already ran or were cancelled before you resume them. Restarting the app or moving the data folder keeps your approvals.

### Mini apps

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/illustrations/04-mini-apps-en-dark.webp" />
  <img alt="Screenshot: a Revenue mini app card in the chat, next to the open mini app window with this month's revenue, a weekly bar chart and revenue sources" src="./assets/illustrations/04-mini-apps-en-light.webp" />
</picture>

A background task can write a page the size of a phone screen and put data in it: that is a mini app. It shows as a card in the chat, opens in a window over the app, and can shrink to a floating dock from the top-right corner. The page can read its data, save data back and message the bot for you: tap a button in the page and the bot gets your decision and carries on.

<details>
<summary>Details</summary>

- Pages run in a sandboxed iframe with no network access.
- Each change to the page is a new version; a task that only replaces the data does not bump the version.
- A docked mini app keeps receiving new data from tasks for 5 minutes, then pauses. A closed one is kept for 30 minutes; after that, opening it starts it again.
- Pages use `window.newbot` to read and save data or message their bot. Existing mini apps keep working with their original API names.
- Pages and data are stored under `apps/<id>/` in the library. Deleting a mini app removes every version and its data. If the page or data changes while you review the deletion, you’ll need to confirm again.

</details>

### Badge and desk

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/illustrations/05-badge-en-dark.webp" />
  <img alt="Max’s badge shows days on the job, chats, abilities and a staff number. Beside it, Release helper wears headphones while working at its desk." src="./assets/illustrations/05-badge-en-light.webp" />
</picture>

A badge hangs at the top of each bot's panel. It shows days on the job, number of chats, abilities and a staff number. Chatting, learning a new flow and finishing a task by a flow all earn experience. Levels go from Lv.1 to Lv.99, and the badge header changes color with the rank. Click the barcode to swipe the badge and see the desk on the back: the bot works there when it is busy and slacks off when idle (watching short dramas, gaming, gazing out the window, napping). Folders on the shelf are flows, sticky notes are routines, and the plant grows with days on the job.

### Also included

- **Customize a bot**. On desktop, right-click a bot in the sidebar and select Customize. You can add instructions for its chats and pick separate models for chat and background tasks. Only you can edit the instructions. They follow the built-in prompt starting with your next chat turn with that bot.
- **Model services**: DeepSeek, OpenAI, Anthropic, Gemini, Qwen, Kimi, Zhipu, Doubao, Grok, MiniMax, SiliconFlow, OpenRouter; Ollama, LM Studio, Bionic and oMLX on your own machine; and custom endpoints. You can also ask a bot to switch models, for example "use Kimi for background tasks from now on". If the model cannot be reached, that run falls back to the main model.
- Under **Settings → Model services → Add account → Custom endpoint**, choose Chat Completions, Responses or Messages to match your provider. Pasting a full request URL selects the protocol automatically. If the service offers no model list, enter a model ID. Testing the connection sends one message after you confirm and may incur a charge.
- In Settings → Model services → **Web search**, choose DeepSeek built-in search or Tavily independently of your main model. To connect Tavily, enter your [Tavily API key](https://app.tavily.com/). For a compatible service, open Custom API address and enter the full search URL. The connection check sends your key to that address and runs one search for “Tavily”, which may incur a charge.
- **Usage**: every model call records its tokens. The usage page sums the last 30 days by day, bot, source and model, and estimates the cost in CNY or USD.
- **MCP**: connect local (stdio) and remote (HTTP) MCP servers under Settings · Tools, in the same `mcpServers` format as Claude Desktop. MCP tools are available to background tasks.
- **Library**: files the bots write and attachments you send live in `library/` in the data directory; the panel's Library tab lists the files each bot wrote.
- **Standalone mobile app**. Connect your phone and Mac to the same Wi-Fi network. In the Mac sidebar, click **Devices** (the computer and phone icon above Settings). For the first phone, choose **Already installed? Pair now** and enable access to create an invitation. For another phone, turn on **Allow phones** and choose **Pair phone**. Scan the QR code in the app or enter the invitation manually.
- **Connect away from home**. After pairing locally, stay on the same Wi-Fi, install [Tailscale](https://tailscale.com/download) on both devices and join the same private network. In Devices on your Mac, select the phone and choose **Set up** beside Tailscale, then **Create invitation**. On the phone, open Connect a computer, scan the code and check the address and full fingerprint. Enter the six-digit code on your Mac and approve remote access separately. Keep your Mac awake with NewBot running and phone access enabled. See the [setup and cellular test guide](docs/mobile.md#tailscale-远程访问) in Chinese.
- **Moving data**: the data directory can be moved, and Settings · Data exports a full backup and imports it back.

<div align="right"><a href="#readme-top">Back to top ↑</a></div>

## Security and privacy

- The local data directory defaults to `~/.new-bot/data`. It holds the SQLite database `app.db` for chats, bots and flows, plus `library/` for files and `skills/` for installed skills.
- Desktop uses system secure storage for model keys and MCP configurations containing `headers` or `env`. Chat databases have no separate database encryption.
- Models, search, web pages, MCP, updates, backups, skills and pairing may contact external services or other devices. Review the recipient and selected materials before sending.
- Read the [privacy notice](PRIVACY.md) for network activity, retention, erasing phone data and MCP compatibility. [Report privacy and security issues privately](SECURITY.md).

> [!WARNING]
> **Background tasks can run commands on your computer.** A task's `run_command` runs shell commands (in the library directory), and the file tools and MCP servers can read and write files outside the library, with the same permissions as you. Connect only model services you trust, and watch what web pages the bots read: a page can hide instructions aimed at the model.

Phone access starts off each time the Mac app launches. Once enabled, it uses HTTPS on port 4318. On the Mac, enter the six-digit code shown on your phone and select the bots and permissions to share. Only bot names are shared by default. Choose Manage next to a phone to review shared bots or withdraw permissions. You can also revoke access for the entire phone.

Tailscale access is off by default and requires no public port forwarding. Remote access needs separate approval and shares only the selected Bot names by default. Choose from the phone’s existing local permissions, up to 14 in total. History access also syncs pinned Bots, groups and basic Bot avatar styles.

For a phone with remote access, choose Manage remote access → Use all local permissions on the Mac. Confirming applies the current standard permissions once to the Bots already shared remotely. It adds no Bots. New local permissions do not carry over automatically. Revoking a local permission also removes it remotely. You can pause or revoke remote access separately and keep local pairing.

**Run tasks on your Mac from your phone.** Update both apps. In Devices on your Mac, select a phone with permission to send messages. Open **Local permissions** and enable Mac execution. For Tailscale, enable remote Mac execution separately under **Remote permissions**. On your phone, select the Mac and look for the execution notice by the message field. Send a message as usual and check the task card for progress and results.

Mac execution requires separate approval even if you selected all permissions. Shared Bots can use their desktop capabilities, including files, commands, external services and delegation to other Bots. Enable this only for trusted phones. See the [authorization and compatibility guide](docs/mobile.md#协议-7-与电脑执行) in Chinese.

## Known limitations

- The time zone is fixed to Beijing time (`Asia/Shanghai`) regardless of your computer's setting. The bots' sense of "now", the default time zone of routines and the times shown in the interface all use it.
- LAN browser access has been removed. If you previously connected in a browser, pair again using the standalone app. Existing app authorizations remain valid.

<div align="right"><a href="#readme-top">Back to top ↑</a></div>

## Development

```sh
npm run check     # format, lint, type check and all tests; must pass before handing in a change
npm run format    # format with Biome and apply the lint fixes it can make
npm run dist:mac  # build the macOS installer into release/
npm run dist:win  # build the Windows installer
npm run dist:linux  # build the Linux installer (AppImage)
```

To release, set `version` in `package.json` and push it, then open Release in the repository's Actions tab, click Run workflow and enter the same version. It builds the installers for all three platforms and publishes them to Releases under the tag `v<version>`.

| Directory | Contents |
| --- | --- |
| `shared/` | Types, constants and zod schemas shared by both runtimes |
| `harness/` | The agent runtime (Node): conversation loop, tasks, tools, prompts, storage |
| `electron/` | Main process and preload |
| `src/` | The interface (React); `src/demo/` is the fake data behind the browser demo |

Dependencies point one way: `shared/` depends on nothing, `harness/` and `src/` depend only on `shared/`, and `electron/` depends on `harness/` and `shared/`. See [AGENTS.md](AGENTS.md) for coding and delivery requirements and the [glossary](docs/glossary.md) for domain terms (both in Chinese).

The standalone mobile app lives in `mobile/`. The [mobile implementation and handover guide](docs/mobile.md) (in Chinese) covers Mac pairing, permissions, data isolation across computers and independent releases.

## Feedback

- [Report security or privacy issues privately](SECURITY.md). For other problems and suggestions, open an [issue](https://github.com/zhukunpenglinyutong/new-bot/issues). For a bug, include the version (bottom left of Settings), your OS and the steps to reproduce it; hide keys and personal details before attaching screenshots.
- Only repository collaborators can open pull requests. Everyone is welcome to discuss proposed changes in an issue.

<details>
<summary><kbd>Star History</kbd></summary>

[![Star History Chart](https://api.star-history.com/svg?repos=zhukunpenglinyutong/new-bot&type=Date)](https://www.star-history.com/#zhukunpenglinyutong/new-bot&Date)

</details>

---

## License

NewBot is available under the [NewBot Community License 1.0](LICENSE). [Read the license guide](docs/licenseGuide.md).

Personal use, internal deployment and internal customization are free at any scale. You may also share original or modified versions for noncommercial purposes under the license.

Get [written commercial permission](COMMERCIAL.md) before offering NewBot, a modified version or access to its functionality to others as a product or service for direct or indirect commercial benefit. This applies even if you distribute it unchanged, publish the source or use AI to help develop it.

[Brand rules](TRADEMARKS.md) · [Third-party notices](THIRD_PARTY_NOTICES.md)

## Disclaimer

Trademarks mentioned here belong to their respective owners.

<!-- LINK GROUP -->

[release-shield]: https://img.shields.io/github/v/release/zhukunpenglinyutong/new-bot?include_prereleases&label=version&color=white&labelColor=black&style=flat-square
[release-link]: https://github.com/zhukunpenglinyutong/new-bot/releases
[license-shield]: https://img.shields.io/badge/license-NewBot%20Community%201.0-white?labelColor=black&style=flat-square
[license-link]: ./docs/licenseGuide.md
[platform-shield]: https://img.shields.io/badge/platform-macOS%20%7C%20Windows%20%7C%20Linux-white?labelColor=black&style=flat-square
[stars-shield]: https://img.shields.io/github/stars/zhukunpenglinyutong/new-bot?color=ffcb47&labelColor=black&style=flat-square
[issues-shield]: https://img.shields.io/github/issues/zhukunpenglinyutong/new-bot?color=ff80eb&labelColor=black&style=flat-square
