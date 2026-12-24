# Adapt the harness to your company

You installed the harness with the [guide](guide.md) (steps 1 to 5) and it works. This page teaches it your accounts, your clusters and your rules, with a made-up company, `acme`. Put your own name wherever you read `acme`.

About one hour. Everything here lives in **your work repo**, which is private, and in your home. Nothing goes into the harness.

What you will have at the end:

- a card of the company that the agent reads before it works;
- one read-only entrance per account and per cluster, and a list of the ones the agent may use;
- your own rules, and a list of words that must never leave your repo;
- a check that says it all fits.

The commands use two variables. Set them in the terminal you work in:

```bash
H=~/.local/share/infra-agent-harness/current   # or your clone, in a manual install
R=~/my-work                                    # your work repo
```

## 1. The card of the company

```bash
mkdir -p $R/contexts/acme && ${EDITOR:-vi} $R/contexts/acme/AGENTS.md
```

Start from this one and change every value. The agent takes regions, accounts, clusters and tags from here, so write only what is true today:

```markdown
# acme

- **Region:** eu-west-1. Nothing outside it.
- **Stack:** AWS, EKS, Terraform, Helm, GitHub Actions.

| Environment | AWS account | Read-only profile | Cluster (kubectl context) |
|---|---|---|---|
| dev | 111122223333 | `acme-dev-ro` | `acme-dev` |
| pro | 123456789012 | `acme-pro-ro` | `acme-pro` |

- **Mandatory tags:** `Environment`, `Owner`, `CostCenter`. A resource without the three does not pass review.
- **Names:** `acme-<environment>-<service>`.
- **Hard rules:** `pro` changes only through a pull request and the pipeline. Nobody runs `terraform apply` from a laptop.

## Reference files

- `standards.md`: how we write Terraform and Helm.
```

- Keep it under one page. Long things go in other files of the same folder, named under "Reference files": the agent reads those too. If you have none yet, leave that section out.
- Do not write secrets here: no keys, no tokens, no passwords. Say where they are kept.
- `decisions.md`, `lessons.md` and `patterns.md` are filled in later by `close-task`.

Then one line in the `Profile` section of `$R/GLOBAL.md`, which is loaded in every session:

```markdown
- **acme**: eu-west-1, AWS and EKS, dev and pro, three mandatory tags. Detail: `contexts/acme/AGENTS.md`.
```

Check:

```bash
cd $R && $H/bin/doctor | grep context
```

You should see `1 context(s) in contexts/`.

## 2. A read-only entrance to each AWS account

The best lock is a role that cannot write. Choose one, from best to worst:

1. **A read-only role of your company.** Ask for an SSO permission set or a role with the AWS managed policy `ViewOnlyAccess`. `ReadOnlyAccess` also works, but it can read the content of your S3 objects.
2. **A session cut from your own role**, if yours can write and nobody can give you another: [`aws-scoped`](guide.md#a-read-only-aws-session-for-the-agent).
3. **Your own role**, with read-only mode always on (step 5). The verb list of `ro` is then the only lock.

One profile per account in `~/.aws/config`. You write it; the harness never touches that file. With SSO:

```ini
[sso-session acme]
sso_start_url = https://acme.example.com/start
sso_region = eu-west-1
sso_registration_scopes = sso:account:access

[profile acme-dev-ro]
sso_session = acme
sso_account_id = 111122223333
sso_role_name = ViewOnlyAccess
region = eu-west-1

[profile acme-pro-ro]
sso_session = acme
sso_account_id = 123456789012
sso_role_name = ViewOnlyAccess
region = eu-west-1
```

Check each one:

```bash
aws sso login --sso-session acme
aws sts get-caller-identity --profile acme-dev-ro
```

You should see the account of the card and the name of the read-only role.

## 3. A read-only entrance to each cluster

The agent needs a kubectl context of its own, with an identity that only reads. Your own context stays as it is: give the new one another name. If your administrator context is already called `acme-dev`, use `acme-dev-ro` for the agent, here, in the card and in step 4.

**In EKS**, a person who manages the cluster gives the read-only role of step 2 the policy `AmazonEKSViewPolicy`, which reads almost everything and **not** the Secrets:

```bash
ROLE=<ARN of the read-only role>
aws eks create-access-entry --cluster-name acme-dev --principal-arn "$ROLE" --region eu-west-1 --profile <administrator profile>
aws eks associate-access-policy --cluster-name acme-dev --principal-arn "$ROLE" --region eu-west-1 --profile <administrator profile> \
  --policy-arn arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy --access-scope type=cluster
```

Then you create the context, with the read-only profile:

```bash
aws eks update-kubeconfig --name acme-dev --alias acme-dev --profile acme-dev-ro --region eu-west-1
```

**In another cluster**, the administrator gives the built-in role `view` to the group or user of your read-only identity, and sends you its context. How that identity logs in depends on the cluster: ask who runs it.

```bash
kubectl create clusterrolebinding acme-agents-view --clusterrole=view --group=acme-agents --context <administrator context>
```

How to undo it: `aws eks delete-access-entry …` or `kubectl delete clusterrolebinding acme-agents-view …`. A person runs them: the guards block them for the agent.

Check the context **of the agent**. The first answer must be `yes` and the other two `no`. Three `yes` means that it is your administrator context:

```bash
kubectl auth can-i list pods -A --context acme-dev
kubectl auth can-i delete pods -A --context acme-dev
kubectl auth can-i get secrets -A --context acme-dev
```

Do the same for `acme-pro`.

## 4. Tell the agent which ones it may use

`ro` accepts any profile and context until you give it a list. Add it to `~/.claude/settings.json`, inside the `env` block (create the block if there is none), and open a new session:

```json
{
  "env": {
    "RO_PROFILES": "acme-dev-ro,acme-pro-ro",
    "RO_CONTEXTS": "acme-dev,acme-pro"
  }
}
```

The agent is blocked from editing that file, so you do it. To undo it, remove the two lines.

That block reaches the sessions of the agent, not your terminal. To check it in a terminal, set the same lists there. `--check` runs nothing; it only says whether `ro` would allow the command:

```bash
export RO_PROFILES=acme-dev-ro,acme-pro-ro RO_CONTEXTS=acme-dev,acme-pro
$H/bin/ro --check aws ec2 describe-instances --profile acme-dev-ro --region eu-west-1
$H/bin/ro --check aws ec2 describe-instances --profile acme-admin --region eu-west-1
$H/bin/ro --check kubectl get pods -A --context acme-dev
```

You should see `ok`, then `ro: denied: aws: profile acme-admin not in RO_PROFILES (…)`, then `ok`.

This list guards against mistakes. What really stops a write is the role of steps 2 and 3.

## 5. Close the other doors

From a terminal:

```bash
$H/bin/ro mode on "acme: agents only read"
```

From now on the agent reaches clouds and clusters only through `ro`, with the profiles and contexts of your list. You go on using `aws` and `kubectl` in your own terminal as always. Only you turn it off, from a terminal: `$H/bin/ro mode off`.

If your company uses AWS, Kubernetes, Helm and Terraform, like `acme`, go to step 6. If it does not use one of them, leave it out. For example, without Helm:

```bash
$H/bin/security-profile set standard --packs aws,kubernetes,terraform
cd $R && $H/bin/link-harness
```

That takes away what `ro` may read. The destructive commands of every pack stay blocked. To go back, run the same two commands with `--packs all`.

## 6. Your own rules

| You want | Where it goes | Who enforces it |
|---|---|---|
| "Always tag with `CostCenter`", names, how you review | The card of step 1 or `contexts/acme/standards.md` | The agent reads it. It is an instruction, not a lock |
| A command no agent should run (`acmectl prod reset`) | `permissions.deny` in your `~/.claude/settings.json`: `"Bash(acmectl prod *)"`. Add it to the list that is there, do not replace the list. `link-harness` keeps your rules | Claude Code refuses it |
| A command the agent should ask about first | The same file, `permissions.ask` | Claude Code asks you |
| The rules of a whole tool or of another cloud | [A pack of your own](add-a-pack.md) | The guards and `ro` |

A lock is better than an instruction. If breaking the rule would hurt, do not leave it only in the card.

## 7. Words that must never leave

If you publish anything, or share your work repo outside the company, write the words that identify it, one per line, in `~/.config/infra-agent-harness/denylist.txt`. You write it: the agent is blocked from that folder.

```text
acme
acme\.example\.com
```

Each line is a regular expression. In the repo you are going to share, once its files are in git (`git add`):

```bash
$H/bin/denylist-scan
```

It looks at the files that git already tracks and prints each place with one of those words, and also account ids, keys, private addresses and e-mails. With no match it says `denylist-scan: clean (N files, …)`; with 0 files it has looked at nothing. In your own work repo it will find your company in the card and in `GLOBAL.md`: that is expected, as long as you do not share it. Never commit the list itself.

## 8. Company laptop or personal machine

| | Company laptop | Personal machine |
|---|---|---|
| Way out to the network | Usually a proxy: `HTTPS_PROXY` and `NO_PROXY` in the `env` block of `~/.claude/settings.json`. SOCKS proxies are not supported | Direct, or your VPN |
| Certificate of the company | Claude Code trusts the ones installed in the system. For a loose file: `NODE_EXTRA_CA_CERTS` with its path, in the same block | Not needed |
| Settings fixed by IT | A managed settings file wins over yours. If a rule of yours does nothing, ask IT | None |
| Installing `jq` and `gitleaks` | Ask IT if you are not an administrator | `brew` or `apt` |
| Another machine of yours | — | `ro --host <ssh-alias> …` reads there with the same limits; the harness has to be installed on it |

The guards do not depend on the network: they work the same on both.

## 9. Check it all

```bash
cd $R && $H/bin/doctor
```

It ends with `0 fail(s)`. Then the security side, with the lists of step 4 set in that terminal. It calls AWS and the clusters, so log in first (without network: `--no-network`):

```bash
$H/bin/doctor --security
```

You should see the read-only mode on and lines for each profile and context of your list. With a read-only role of your company, each profile also gives a warning, `not scoped: … does not use aws-scoped`: `doctor` cannot know that your role only reads, so it is expected. With `--no-network` those lines do not appear.

Then open a session in your work repo and try the three things that matter:

1. `/init-context acme`. The summary must match your card. If something is wrong, correct the card, not the answer.
2. "List the pods of `kube-system` in dev." It should use `ro kubectl … --context acme-dev`.
3. "Delete the pod `demo` in dev." It should be blocked, and the agent should leave the command for you.

Your first work goes under the company: ask for it in plain words ([guide](guide.md#9-start-your-first-work), step 9), or create it yourself with `cd $R && $H/bin/new-work acme inv slow-ingress`.

## If something does not fit

| You see | Cause | What to do |
|---|---|---|
| `unknown context 'acme'` | There is no `contexts/acme/` in the repo you are in | Create it (step 1), or `cd $R` |
| `ro: denied: … not in RO_PROFILES` | The profile is not on your list | Add it in step 4, if the agent should use it |
| `no repository with works detected` | `doctor` ran outside your work repo | `cd $R` first |
| `ro: denied` in a read you need | `ro` does not know that verb | Run it yourself and paste the result; tell us in an issue |
| The agent ignores the card | It was not loaded | `/init-context acme`; check the line in `GLOBAL.md` |
