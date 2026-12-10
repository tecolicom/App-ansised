# ansised Colored Captures Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** 置換文字列の `$&` `$1`... に元の色を持たせ、置換文字列に書いた色の後ろで元の色に戻す。

**Architecture:** `Text::ANSI::Sed::ansi_replace` で、平文の各位置の色の状態を求める。`colored => 1` のとき、コード参照を呼ぶ間だけ `*main::&`、`*main::1`... を色付きの値に差し替える。置換結果がシーケンスを含めば、後ろでリセットして範囲の終わりの色の状態を付け直す。

**Spec:** `.superpowers/specs/2026-12-10-ansised-colored-captures-design.md`

## Global Constraints

- `use v5.14`。依存を増やさない。
- 色を含まない入力の出力は今と同じ（t/01_replace.t の既存のテストがすべて通る）。
- コミットメッセージの末尾は `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` のみ。
- 終わったら `cpanm .` で入れ直す。

## Review Focus

1. 色のない行では出力のバイト列が今と変わらない（Task 1, 2）。
2. `g` で複数回マッチしても、差し替えた変数が次のマッチに漏れない（Task 2）。
3. 長さ 0 のマッチ（`s/^/$&/` など）で `$&` が空のまま（Task 2）。
4. マッチしなかったグループ（`(a)|(b)` の片方）の `$1` が undef のまま（Task 2）。
5. `e` フラグでは色なしのキャプチャ（Task 3）。

---

### Task 1: 置換の後ろの色の付け直し

**Files:** Modify `lib/Text/ANSI/Sed.pm`; Test `t/01_replace.t`

- 色の状態: `sgr_state` 相当を内部関数 `_state(\@pre, $p)`（位置 p の文字の直前までの SGR の状態）として持つ。リセットは `\e[m` `\e[0m`、`\e[0;...m` はリセット後その色。
- 置換結果 r が `\e` を含むとき、範囲の後ろに置くのは「`\e[m` + 範囲の終わりの状態 + 範囲の中の SGR 以外のシーケンス」。含まないときは今と同じ。

Tests:
- `R("\e[1maxb\e[m", qr/x/, "\e[7mX\e[m")` の結果で、`X\e[m` の後に `\e[1m` が付き、`b` が太字のまま: `like ..., qr/\e\[7mX\e\[m\e\[m\e\[1mb/`。
- `R("\e[1maxb\e[m", qr/x/, "Y")` は今と同じ `"\e[1maYb\e[m"`。
- 範囲の中の EL が残る: `R("a\e[Kxb", qr/ax/, "\e[7mY\e[m")` が `\e[K` を含む。

Commit: `Restore colors after a replacement with sequences`

### Task 2: colored => 1

**Files:** Modify `lib/Text/ANSI/Sed.pm`; Test `t/01_replace.t`

- `ansi_replace(..., colored => 1)`: コード参照を呼ぶ前に、`$&` と `$1..$#-` の色付きの値を作り、`local *{"main::&"}`、`local *{"main::$n"}` で差し替えて呼ぶ。グループが undef なら差し替えない。
- 区間 [a,b) の色付きの値 = （a の状態 ≠ 地の色 なら `\e[m` + a の状態）+ 元の文字と区間内のシーケンス + （b の直前の状態 ≠ 地の色 なら `\e[m` + 地の色）。地の色 = マッチの始まりの状態。

Tests:
- `R("\e[35mfile.c\e[36m:\e[32m12\e[36m:\e[mtext", qr/^(.*?):(\d+):/, sub { "$2 $1: " }, colored => 1)` の結果で、`12` が `\e[32m` の後、`file.c` が `\e[35m` の地の色のまま: `like ..., qr/\e\[32m12\e\[m\e\[35m file\.c: /`。
- `R("\e[31mab\e[32mcd\e[m", qr/.*/, sub { $& }, colored => 1)` を色を除くと `abcd`、`cd` が緑: `like ..., qr/\e\[32mcd/`。
- 色のない行: `R("foo bar", qr/(\w+)/, sub { "[$1]" }, global => 1, colored => 1)` が `"[foo] [bar]"`。
- `R("ab", qr/(a)|(b)/, sub { defined $2 ? "2" : "1" }, global => 1, colored => 1)` が `"12"`。
- `colored` なしでは今と同じ（色なしの `$1`）。
- 漏れ: 呼んだ後で `"xy" =~ /(x)/; is $1, 'x'`。

Commit: `Give colors to captures with colored option`

### Task 3: ansised で有効にする

**Files:** Modify `lib/App/ansised.pm`, `script/ansised`（POD）, `lib/Text/ANSI/Sed.pm`（POD）; Test `t/03_run.t`

- `parse_script` の結果に `colored => !$f{e}`（`-E` では常に 1）を加え、`ansi_replace` に渡す。
- POD: 色付きのキャプチャ、置換文字列の色の後ろで元の色に戻ること、`e` と `$+{name}` は色なし。

Tests (`t/03_run.t`):
- `q('s/^(.*?):(\d+):/$2 $1: /')` に stdin `"\e[35mfile.c\e[36m:\e[32m12\e[36m:\e[mtext\n"` で、結果が `\e[32m12` を含む。
- `q(-E 's/(b+)/[\1]/')` に `"a\e[31mbb\e[mc\n"` で `\e[31mbb` を含む。
- `q('s/(\w+)/length($1)/e')` に `"\e[31mabc\e[m\n"` で `3` を含む。

Commit: `Use colored captures in ansised`; then `cpanm .`
