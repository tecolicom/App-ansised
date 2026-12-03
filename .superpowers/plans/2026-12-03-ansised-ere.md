# ansised -E Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `ansised -E` で `sed -E` の記法を受け入れ、書記素単位でマッチさせる。

**Architecture:** 新モジュール `App::ansised::ERE` が、ERE のパターンと sed の置換文字列を Perl のソース文字列に変換する。`parse_script` はその結果を今と同じ方法でコンパイルし、同じ形のハッシュを返す。`Text::ANSI::Sed` は変更しない。

**Tech Stack:** Perl 5.14 以上、Getopt::EX::Hashed、Test::More、Minilla

**Spec:** `.superpowers/specs/2026-12-02-ansised-ere-design.md`

## Global Constraints

- Perl 5.14 で動くこと。`\b{gcb}`（5.22 以降）は使わない。依存モジュールを増やさない。
- `-E` なしの動作を変えない。今あるテストは変更せずに通す。
- エラーは `ansised: <メッセージ>: <スクリプト>` の形式、終了値 2。
- コミットには `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` を付け、`Claude-Session:` は付けない。push しない。

## Review Focus

- `a*?` `a++` が Perl の最短一致や強欲な量指定子として働かないこと（Task 1）
- パターン中の `$x` `@x` `#` が変数やコメントにならないこと（Task 1）
- `\1` の直後に数字が続くとき、`\10` と解釈されないこと（Task 1、Task 2）
- 置換文字列の `$` `@` と NUL がそのまま出ること（Task 2）
- マッチしなかったグループの参照が警告なしに空になること（Task 2）

---

### Task 1: パターンの変換

**Files:**
- Create: `lib/App/ansised/ERE.pm`
- Test: `t/04_ere.t`、`t/00_compile.t`（`App::ansised::ERE` を追加）

**Interfaces:**
- Produces: `App::ansised::ERE::ere_pattern($pattern)` → リストで `($perl_regex_string, $group_count)`。構文エラーは改行で終わるメッセージで die する。輸出は `@EXPORT_OK`。

**変換規則:** `$X = '(?![\p{GCB=EX}\p{GCB=SM}\x{200D}])'`（単独の判定）とする。

| 入力 | 出力 |
|---|---|
| `.` | `\X` |
| リテラル（`\X` で区切った書記素） | `quotemeta` + `$X` |
| `[...]` の単独文字 | 各書記素をリテラルと同じ形にした選択 |
| `[...]` の範囲とクラス | `(?=[...])\X` |
| `[^...]` | `(?!<肯定形>)\X` |
| `\w \W \s \S` | `(?=\w)\X` など |
| `\<` `\>` | `\b(?=\w)` `\b(?<=\w)` |
| `^` `$` | `\A` `\z` |
| `\1` | `\g{1}` |
| 量指定子 | `(?:<対象><量指定子>)` で包み、次の量指定子の対象にする。`{,m}` は `{0,m}` |

エラー: 対象のない量指定子（`(?` `^*` を含む）、不正な `{}`、対応しない括弧、閉じない `[`、未定義のクラス名、逆順の範囲、存在しないグループの参照、表にない `\` + 英数字、末尾の `\`、空のパターン。

- [ ] **Step 1: 失敗するテストを書く**（`$e = "e\x{301}"`、`$ga = "か\x{3099}"`、`$cell` は kitty のセル 4 個）

```perl
sub t { my($in, $pat, $expect) = @_;
        my($re) = ere_pattern($pat);
        is $in =~ s/$re/x/gr, $expect, "$pat" }

t "$e$ga",      '.',            'xx';
t $cell,        '^.{3}',        'x' . substr($cell, 9);
t "e$e",        'e',            "x$e";
t $e,           $e,             'x';
t "e$e",        '[e]',          "x$e";
t "e$e",        '[^e]',         'ex';
t "$e $ga",     '[^ ]',         'x x';
t "caf$e!",     '[[:alpha:]]+', 'x!';
t "$ga",        '[ぁ-ん]',      'x';
t "$e-",        '\w',           'x-';
t 'a]b-c^',     '[]^-]',        'axbxcx';
t 'a\b',        '[\]',          'axb';
t 'foo bar',    '\<.',          'xoo xar';
t 'aab b',      '^a*?',         'xb b';
t 'aab b',      'a++',          'xb b';
t 'aab b',      '^a{,2}',       'xb b';
t 'abab0',      '(ab)\10',      'x';
t 'a$x@y#z',    '\$x@y#',       'axz';
t 'a.b',        '\.',           'axb';
t 'cat dog',    '(cat|dog)',    'x x';

is +(ere_pattern('((a)|b)'))[1], 2, 'group count';

for my $bad ('(?:a)', '*a', '^*', 'a{', 'a{2,1}', '(a', 'a)', '[a', '[[:foo:]]',
             '[z-a]', '(a)\2', '\d', 'a\\', '') {
    ok !eval { ere_pattern($bad); 1 }, "error: $bad";
    like $@, qr/\A[^\n]+\n\z/, "message: $bad";
}
```

- [ ] **Step 2:** `prove -l t/04_ere.t` → モジュールがなく FAIL
- [ ] **Step 3:** `ere_pattern` を `\G...` と `/gc` の字句解析で実装する。未定義のクラス名は POSIX の 12 種類と照合する。短い POD を付ける。
- [ ] **Step 4:** `prove -lr t` → PASS、警告なし
- [ ] **Step 5:** コミット "Add ERE pattern translator"

### Task 2: 置換文字列の変換

**Files:**
- Modify: `lib/App/ansised/ERE.pm`
- Test: `t/04_ere.t`

**Interfaces:**
- Produces: `ere_replacement($replacement, $group_count)` → Perl の式（二重引用符文字列）のソース。呼び出し側が `sub { ... }` に入れてコンパイルする。エラーは `ere_pattern` と同じ。

リテラルは 1 文字ずつ `\x{HEX}` で出力する。`&` は `${\($& // "")}`、`\1` は `${\($1 // "")}`、`\U \L \u \l \E` はそのまま出す。

- [ ] **Step 1: 失敗するテストを書く**

```perl
sub r { my($in, $pat, $repl, $expect) = @_;
        my($re, $n) = ere_pattern($pat);
        my $src = ere_replacement($repl, $n);
        my $code = eval "sub { $src }" or die $@;
        is $in =~ s/$re/$code->()/er, $expect, "$pat -> $repl" }

r 'ab',  '(a)(b)',   '\2\1',        'ba';
r 'b',   'b',        '[&\&]',       '[b&]';
r 'a',   'a',        'user@host$1', 'user@host$1';
r 'a',   '(a)',      '\10',         'a0';
r 'b',   '(a)|b',    '<\1>',        '<>';
r 'foo', '.+',       '\u&-\U&\E-&', 'Foo-FOO-foo';
r 'a',   'a',        'x\ty\\\\"',   "x\ty\\\"";
r 'a',   'a',        "\0日本",      "\0日本";

ok !eval { ere_replacement('\2', 1); 1 }, 'invalid reference';
ok !eval { ere_replacement('\q', 0); 1 }, 'unknown escape';
```

- [ ] **Step 2:** FAIL を確認
- [ ] **Step 3:** 実装
- [ ] **Step 4:** `prove -lr t` → PASS、警告なし
- [ ] **Step 5:** コミット "Add sed replacement translator"

### Task 3: -E オプション

**Files:**
- Modify: `lib/App/ansised.pm`
- Test: `t/02_script.t`、`t/03_run.t`

**Interfaces:**
- Consumes: `ere_pattern`、`ere_replacement`
- Produces: `parse_script($script, extended => $bool)`。戻り値の形は今と同じ。オプションは `regexp_extended`（`-E`、`--regexp-extended`）。

`extended` のとき: フラグは `[giIp]*` だけを受け入れる。パターンの `\` + 区切り文字は `\` を外してから渡す（`\\` の組を先に読み、`\\/` を誤って崩さない）。置換文字列はそのまま渡す。

- [ ] **Step 1: 失敗するテストを書く**（`t/03_run.t`）

```perl
test option => q(-E 's/^(.{2})./\1x/'),  stdin => "e\x{301}か\x{3099}z\n", expect => "e\x{301}か\x{3099}x\n";
test option => q(-E 's/日本語/[&]/'),    stdin => "\e[31m日本\e[m語\n",    expect => "\e[31m[日本語]\e[m\n";
test option => q('s/a+/x/' -E),          stdin => "aab\n",                 expect => "xb\n";
test option => q(--regexp-extended -e 's/B/x/I' -e 's/x/&&/'), stdin => "ab\n", expect => "axx\n";
test option => q(-nE 's/a/A/p'),         stdin => "a\nb\n",                expect => "A\n";
test option => q(-E 's|a\|b|x|g'),       stdin => "ab|\n",                 expect => "xx|\n";
test option => q(-E 's/a\/b/x\/y/'),     stdin => "a/b\n",                 expect => "x/y\n";
test option => q('s/^.{2}/x/'),          stdin => "e\x{301}か\n",          expect => "xか\n";  # 標準は変わらない
is ansised('-E', $_, '/dev/null')->run->status, 2, "-E error: $_"
    for 's/a/b/e', 's/a/b/x', 's/(?:a)/b/', 's/a/\1/', 's//x/';
```

`t/02_script.t` には、エラーメッセージが `ansised: ` で始まり `: s/(?:a)/b/\n` で終わることを加える。

- [ ] **Step 2:** FAIL を確認
- [ ] **Step 3:** 実装
- [ ] **Step 4:** `prove -lr t` → PASS、警告なし
- [ ] **Step 5:** `[a-z]` `(a|b)+` `\1` `&` などを使った ASCII の例 10 個ほどを `/usr/bin/sed -E`、`gsed -E`、`ansised -E` に通し、結果が同じことを確かめる
- [ ] **Step 6:** コミット "Add -E option"

### Task 4: マニュアルとインストール

**Files:**
- Modify: `script/ansised`、`Changes`、生成物（README.md、META.json）

- [ ] **Step 1:** SYNOPSIS と OPTIONS に `-E` を加え、SCRIPT の後に「EXTENDED REGULAR EXPRESSIONS」の節を書く。内容は設計メモの表、区切り文字、sed との違い（選択の優先順、空パターン、番号指定、`M` と `e` フラグ）。「Characters and graphemes」に、標準の記法では `[^ ]` や `\w` もコードポイント単位であることを加える。
- [ ] **Step 2:** 載せた例をすべて実行し、出力が一致することを確かめる。`podchecker script/ansised lib/App/ansised/ERE.pm` → エラーなし
- [ ] **Step 3:** `minil build` → 成功。生成物を更新
- [ ] **Step 4:** コミット "Document -E option"
- [ ] **Step 5:** `cpanm .` で入れ直し、`~/perl5/bin/ansised -E` の動作を確かめる
