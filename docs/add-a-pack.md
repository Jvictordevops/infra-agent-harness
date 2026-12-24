# Add a pack

A pack is a folder under `packs/` with the rules for one cloud or tool: what may be read, what is destructive, which files and commands hold secrets. The guards read it; you never edit a guard. You need one when an agent uses a command the [installed packs](../packs/README.md) do not cover.

What each file means is in [Files of a pack](../packs/README.md#files-of-a-pack). This page is the order to write them in. The example is [`acmectl`](../examples/packs/acmectl), a made-up command of an on-premises platform.

Every folder under `packs/` is active. That is why the example lives in `examples/`.

## 1. Work on your own copy

An installed plugin is replaced on update, so a pack added inside it is lost. Use a clone (or a clone of your fork) and load the plugin from it:

```bash
git clone https://github.com/Jvictordevops/infra-agent-harness ~/infra-agent-harness
claude plugin marketplace remove infra-agent-harness   # only if you had added it: this also uninstalls it
claude plugin marketplace add ~/infra-agent-harness
claude plugin install infra-agent-harness@infra-agent-harness
```

You should see `Added marketplace` and `Installed plugin`. Claude Code reads a local marketplace in place: your changes apply in the next session, or after `/reload-plugins`. To update, `git pull` in the clone. A clone is not write-protected as the installed copy is: the agent can edit it, so review its changes. These steps are for Claude Code.

Run the next commands from the root of the clone. The tests need `bash`, `jq`, `git` and `python3`.

## 2. Start from the example

```bash
cp -R examples/packs/acmectl packs/<name>   # <name>: lowercase letters, digits, hyphens
tests/run packs/<name>
```

You should see `run: 1 test scripts passed`. Now you change a pack that works, one rule at a time.

## 3. List the verbs of your tool

Read its help and put every command in one of three groups:

| Group | In `acmectl` | Where it goes |
|---|---|---|
| Only reads | `project`, `server`, `volume`: `list`, `show` | `ro.sh` allows them |
| Changes | `server restart` | `permissions.json` `ask` |
| Destroys, or shows a secret | `delete`; `secret show` | `destructive.rules` and `deny`; `secret-commands` |

A verb you are not sure about is not a read. Also write down: which option picks the account or cluster, and where the tool keeps its token.

## 4. Write the reads: `ro.sh`

`ro.sh` is an allow-list: name what passes and refuse everything else.

- Allow exact commands, not "anything but delete".
- Make the account or cluster option mandatory, so a read never goes to whatever happens to be the default.
- Refuse that option given twice (`opt_once`): the check reads the first, most tools use the last.
- Allow options one by one. A list of forbidden ones misses shortened options (`--si` for `--site`) and options that run a program, write a file or change the token or server.
- Refuse the output formats that carry secrets, if your tool has them (see `check_helm`).

```bash
bin/ro --check acmectl server list --site s1     # your tool and options
bin/ro --check acmectl server delete a --site s1
```

You should see `ok`, then `ro: denied: …`. `--check` runs nothing.

A tool that `bin/ro` should not run needs no `ro.sh`: delete the file. With its name in `guard-tools`, read-only mode then blocks it entirely.

## 5. Write the rest

One file at a time. Delete the files you do not need.

1. `guard-tools`: the command names. In read-only mode they only run through `bin/ro`. You should see the block when you run step 6.
2. `destructive.rules`: one `name|regex` per destroying verb, blocked in every mode. Use `<P>tool<G><S>verb<E>`: `<G>` accepts options and words before the verb, `<E>` stops `delete` from matching `delete-me`.
3. `credential-files`: the token and key files. Start with `~/` or `**/`.
4. `secret-commands`: the commands that print a secret. Do not allow them in `ro.sh` either.
5. `permissions.json`: `deny` for what destroys, `ask` for what changes. These are Claude Code patterns where `*` is any text, a second layer next to `destructive.rules`.

## 6. Test before you trust it

Edit `packs/<name>/tests.sh`. For **each** rule write one case that passes and one that blocks. The helpers are listed at the top of [`tests/lib/pack-test.sh`](../tests/lib/pack-test.sh).

```bash
tests/run packs/<name>    # your pack
tests/run tests/packs     # every pack is well formed
tests/run tests/floor     # the protections that no pack or profile may lose
```

Each should end with `run: 1 test scripts passed`. A failure names the case. Then remove one rule, run your tests again, and see them fail. Put the rule back.

A `ro_no` case also passes when your tool is not loaded at all, so keep `ro_ok` cases next to it.

## 7. Switch it on

```bash
.github/scripts/generate-docs        # adds your pack to the generated lists
tests/run tests/docs                 # fails until the line above has run
```

You should see `wrote README.md, docs/reference.md`, then a pass. Add a row for your pack to the table at the top of [packs/README.md](../packs/README.md) by hand.

Then, in a terminal, from your work repo:

```bash
~/infra-agent-harness/bin/link-harness --dry-run   # what it would change
~/infra-agent-harness/bin/link-harness             # adds your deny/ask and Read rules
~/infra-agent-harness/bin/doctor
~/infra-agent-harness/bin/security-profile show
```

You should see your pack after `packs:` in the last one. If your profile lists packs by name, yours is not chosen yet and `bin/ro` refuses its tool. Only you change the profile, from a terminal: see [Choosing packs](../packs/README.md#choosing-packs-only-permissions-go). The blocks of a pack apply even when it is not chosen.

To share the pack, see [CONTRIBUTING.md](../CONTRIBUTING.md#adding-a-pack).

## Typical mistakes

- **Running the example's tests in `examples/`.** They find the harness two folders up: copy the folder to `packs/` first.
- **`[ test ] && deny …` as the last line of `check_<tool>`.** When the test is false the function returns 1 and `bin/ro` stops with no message. Use `case`, `if`, or `[ … ] || deny …`.
- **An empty value.** `--site=` gives an empty string, and `in_list` accepts anything while `RO_CONTEXTS` is empty. Refuse empty values yourself.
- **`deny` patterns that expect the verb right after the tool.** `Bash(acmectl delete *)` does not match `acmectl server delete x`.
- **A rule without `<G>`.** `tool --site s1 delete` gets through.
- **A tool name with `-` or `_`.** `ro_tool` accepts only lowercase letters and digits. Such a tool can be blocked (`guard-tools`, rules) but not run through `bin/ro`.

## Google Cloud and Azure

The core already blocks `gcloud` and `az` in read-only mode, so do not repeat them in `guard-tools`. Without a pack, nothing blocks `gcloud … delete` or `az … delete` when read-only mode is off, and there are no reads through `bin/ro`. A pack adds the reads (`ro.sh`), the blocks in every mode (`destructive.rules`, `deny`), the token files and the commands that print tokens (`gcloud auth print-access-token`, `az account get-access-token`).
