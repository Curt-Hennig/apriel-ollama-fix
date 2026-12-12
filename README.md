# Fix: Apriel 1.6 15B Thinker won't run in Ollama

If you pulled **Apriel-1.6-15b-Thinker** (including the uncensored
`Apriel-1.6-15b-Thinker-Magic_alpha-decensored_MPOA` GGUF that the
[all-uncensored-ai](https://github.com/51bodila/all-uncensored-ai) installer recommends)
and Ollama fails with:

```
Error: llama-server process has terminated: exit status 1: error: Unable to generate parser
for this template. Automatic parser generation failed: [json.exception.parse_error.101]
parse error at line 1, column 43: syntax error while parsing object key ...
```

this repo fixes it in about a minute. The model itself is unchanged.

## Why it happens

The GGUF file has the model's original chat template stored inside it. That template
includes a tool-calling example (`{"name": ..., "arguments": <args-dict-1>}`) that
Ollama's built-in template parser can't read, so the model never starts.
Adding a `TEMPLATE` to a Modelfile does **not** help, because Ollama still reads the
template stored inside the file.

## The fix

Write a simple chat template into a copy of the GGUF, then create the Ollama model from
that copy. Tool calling is left out; chat and step-by-step reasoning work normally.

### Windows (one command)

Requires [Ollama](https://ollama.com/download) and Python 3.

```powershell
git clone https://github.com/Curt-Hennig/apriel-ollama-fix
cd apriel-ollama-fix
.\fix-apriel.ps1
ollama run apriel
```

If Windows says "running scripts is disabled on this system", run it this way instead:

```powershell
powershell -ExecutionPolicy Bypass -File .\fix-apriel.ps1
```

Options:

```powershell
.\fix-apriel.ps1 -Ref hf.co/<org>/<repo>-GGUF:Q4_K_M -Name apriel -Context 16384
```

- `-Ref`: the model you pulled (default: the decensored MPOA Q2_K)
- `-Name`: the name you'll use with `ollama run`
- `-Context`: chat memory size. 16384 keeps the Q2_K fully on an 11 GB card; raise it if you have more VRAM

### macOS / Linux (manual)

```bash
REF=hf.co/mradermacher/Apriel-1.6-15b-Thinker-Magic_alpha-decensored_MPOA-GGUF:Q2_K
ollama pull "$REF"
BLOB=$(ollama show "$REF" --modelfile | awk '/^FROM /{print $2}' | xargs ls -S | head -1)
python3 -m venv /tmp/gguf && /tmp/gguf/bin/pip install -q gguf
/tmp/gguf/bin/gguf-new-metadata --chat-template "$(cat chat_template.jinja)" --force "$BLOB" model.gguf
ollama create apriel -f Modelfile
rm model.gguf && ollama rm "$REF"   # optional cleanup
```

## Tested

- Windows 11, Ollama 0.40.22, GTX 1080 Ti 11 GB
- Before: crashes on load. After: correct answers, about 39 tokens/s, 100% on GPU at 16K context

## Notes

- The model thinks out loud first, then answers after a `[BEGIN FINAL RESPONSE]` line.
- The model weights aren't redistributed here. You download them from Hugging Face as usual.
- This is a workaround until Ollama's parser handles the original template.

## License

MIT
