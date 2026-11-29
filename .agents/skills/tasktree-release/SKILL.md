---
name: tasktree-release
description: Task Tree の Windows 配布を依頼されたとき、タグの CI 完了、GitHub Release、公開物の照合、Desktop 版の反映を確認する。
---

# Task Tree の Windows 配布

1. 公開する差分とリモートの `main` を確認する。動作確認の了承後に対象の変更をコミットする。公開する場合は `package.json`、`src-tauri/tauri.conf.json`、`src-tauri/Cargo.toml`、`src-tauri/Cargo.lock` のアプリ自身の版をそろえ、数字だけのタグを付ける。main とタグの push は公開を依頼された範囲で行い、両方が想定のコミットを指すことを確認する。配布の構成は [docs/desktop.md](../../../docs/desktop.md) を参照する。
2. タグの push 後に、リポジトリルートで `bash .agents/skills/tasktree-release/scripts/release.sh TAG` を実行する。スクリプトがタグに対応する CI を約1分間隔で確認し、公開 ZIP の SHA-256 を照合する。通常の途中ログはファイルに集める。失敗時は表示された作業ログから原因を調べる。
3. Desktop 版も更新する依頼では `--desktop` を付ける。Desktop 版が起動中なら、通常終了と再起動の了承を得てから `--close-task-tree` も付ける。差し替え後はバックアップと Desktop の EXE の SHA-256 を確認する。
