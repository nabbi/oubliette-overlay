# mail-filter/rspamd

Kept for two patches to the `gpt` plugin (`src/plugins/lua/gpt.lua`) that
neither ::gentoo nor rspamd 4.3.4 has:

- `rspamd-4.2.3-gpt-cache-context.patch`: the verdict cache was keyed on the
  prompt and the text part only, so a known text got its old verdict back even
  when the context (`llm_context`, `search_context`, `context_augment`)
  differed. The key now includes a hash of the context.
- `rspamd-4.2.3-gpt-merge-system.patch`: adds `context.merge_system`, off by
  default. It appends the context to the prompt's system message instead of
  sending a second one, which llama.cpp's Qwen3.5 template rejects:
  `HTTP 500 System message must be at the beginning`.

The rest is ::gentoo's 4.3.4 ebuild, with `KEYWORDS` cut to `~amd64`.

On a bump, start from ::gentoo's ebuild and re-add the two patches. Drop the
package once upstream has both changes.
