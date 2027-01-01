# Local model attribution

Murmur offers separately downloaded models. This APK bundles inference runtimes, not the model weights. Murmur modifies the execution and editing pipeline; it is not endorsed by the model publishers.

## Telegram TinyASR, INT4

[TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR/tree/e536ec4abc61625b162a37275b9bdb6b23c1cc5d) supplies the API v10 English, Russian and Ukrainian pack, TinyLID and Silero VAD. Murmur downloads 39,215,792 bytes and unpacks 44,904,906 bytes without modifying model weights. The Android catalogue pins sizes and SHA-256 digests for both forms. No other language packs or paragraph model are included.

The [tinyasr runtime](https://github.com/dkaraush/tinyasr/tree/caecfc07cc1ebc5cc13337642ae7641c56455a6d) and Telegram models use Apache 2.0. Murmur builds the upstream C API from source and adds a separate Android JNI bridge. [Silero VAD](https://github.com/snakers4/silero-vad) is MIT licensed, copyright 2020-present Silero Team. Both licences are included under `assets/licenses/tinyasr/`. Telegram credits [ESPnet YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (CC BY 3.0) as a primary training source.

## Moondream Parakeet Ultra, INT8 ONNX

Creator of the further-trained model: Moondream, based on NVIDIA Parakeet TDT 0.6B v3. Source: https://huggingface.co/moondream/parakeet-ultra at revision `73175eb7aeb0d82f1e2a6b53b3aabc10a90bcd0b`.

Model licence: Creative Commons Attribution 4.0 International, https://creativecommons.org/licenses/by/4.0/ . Attribution to Moondream and NVIDIA is retained. This model is separate from the original v3 download; existing downloaded models are not overwritten or deleted during upgrade.

The in-app download uses tpmaerk's Sherpa-ONNX INT8 conversion: https://huggingface.co/tpmaerk/parakeet-ultra-sherpa-onnx-int8 at revision `b86784a3a5356cbd126f710b61cd90c5fe5898f1`, also CC BY 4.0. The converter maps the source checkpoint back to NeMo tensor names, casts source F16 tensors to F32 for export, omits Ultra's six extra `vad_head.*` tensors and applies dynamic INT8 quantization. The tokenizer matches the pinned original v3 tokenizer. Murmur uses its own existing audio segmentation; Photon's built-in VAD and GPU speed claims do not apply to this integration. Murmur does not further train these weights.

The four-file bundle is **670,576,838 bytes**. Each file's exact size, immutable URL and SHA-256 checksum are pinned in `android/app/src/main/assets/native-models.json`; downloads verify all four before marking the model ready. The CPU inference runtime remains Sherpa-ONNX 1.13.8. The shared attributed BPE vocabulary described below supports personal terms in both Parakeet models.

## NVIDIA Parakeet TDT 0.6B v3

Creator: NVIDIA. Source: https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3

Model license: Creative Commons Attribution 4.0 International, https://creativecommons.org/licenses/by/4.0/

The in-app download uses the INT8 ONNX conversion published by csukuangfj: https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8 at revision `2bda32ec70b097a55adaa07d9a7173915b43cc78`. This conversion changes the weight format and quantization. Murmur does not fine-tune these weights. The file manifest records pinned SHA-256 checksums. Sherpa-ONNX is Apache-2.0: https://github.com/k2-fsa/sherpa-onnx

The APK also contains a small derived tokenizer vocabulary for personal-word decoding, `speech/parakeet-v3.vocab`. Source: NVIDIA's `tokenizer.json` at revision `541d1f99c6b0c3cd0b11a95167540bb8edefd82b` of the official model repository, under the same CC BY 4.0 attribution. Source SHA-256: `bd321b096832a3f270bd3b2a88823957920f1a5c5ada71114a26ea729d0cbe91`. Murmur converts its 8,192 token pieces and BPE merge ranks into Sherpa's vocabulary format without changing token IDs. The generated vocabulary SHA-256 is `734291878abbba0ac4117e5cc50798bf19077917cc5609102e5037f497a4d447`. Reproduce with `node scripts/build-speech-vocabulary.mjs`. This is a tokenizer-format conversion, not a change to the model weights.

## Qwen3 1.7B

Creator: Qwen team, Alibaba Cloud. Source and Apache-2.0 license: https://huggingface.co/Qwen/Qwen3-1.7B

The in-app download uses Google's LiteRT community INT4 conversion: https://huggingface.co/litert-community/Qwen3-1.7B at revision `73fbc3fe8271c162a603ee66f6e7ed25b6211195`. This conversion changes the weight format and quantization. Murmur does not fine-tune these weights. LiteRT-LM is Apache-2.0: https://github.com/google-ai-edge/LiteRT-LM

## NVIDIA Nemotron 3.5 ASR Streaming 0.6B

Creator and Q8 GGUF conversion: NVIDIA. Source: https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b

License: Open Model, Data & Weights licence 1.1, https://openmdw.ai/license/1-1/ . The pinned official Q8_0 GGUF is revision `ea30d66debe3740a08b573244286791d423d6b3e`, filename `nemotron-3.5-asr-streaming-0.6b.q8_0.gguf`. Murmur downloads it as `model.gguf` without altering the weights.

## NVIDIA Nemotron Speech Streaming English 0.6B

Creator and Q8 GGUF conversion: NVIDIA. Source: https://huggingface.co/nvidia/nemotron-speech-streaming-en-0.6b

License: NVIDIA Open Model License, https://www.nvidia.com/en-us/agreements/enterprise-software/nvidia-open-model-license/ . This differs from the multilingual model's licence. Revision `ebe59e5a817142986528bbbee5dba8db7b38ed50`, filename `nemotron-speech-streaming-en-0.6b.q8_0.gguf`, downloaded as `model.gguf` without altering the weights.

The native runtime is NVIDIA NeMo-Speech.cpp, Apache-2.0, revision `b809bbb467fb2da2be0042fff5ef1f503828c9cf`: https://github.com/NVIDIA/NeMo-Speech.cpp . The build uses its pinned GGML/llama.cpp dependency, revision `bd4f514db14d87fded667787a7a963bfbaa98e89` (MIT), and SentencePiece v0.2.0, revision `17d7580d6407802f85855d2cc9190634e2c95624` (Apache-2.0). Runtime licences, NOTICE and third-party notices are copied into APK assets during the build. Murmur adds an Android JNI bridge and packaging adjustments; these changes do not modify model weights.

## Piper Alba medium, British English

Voice conversion: https://huggingface.co/csukuangfj/vits-piper-en_GB-alba-medium , revision `7e469a54c7a4f5bd191cae788e197266e2c9c5ac`. The Alba model card credits the University of Edinburgh speech dataset: https://datashare.ed.ac.uk/handle/10283/3270 , CC BY 4.0. The voice was fine-tuned from the US English Lessac medium voice. Its original model card accompanies the download and is included in APK attribution assets. Murmur does not fine-tune the voice.

Piper's original repository moved to https://github.com/OHF-Voice/piper1-gpl . Murmur uses Sherpa-ONNX's VITS/Piper inference, rather than bundling the Piper Python engine. The eSpeak NG phonemizer and its data are GPL-3.0; this is **not** an entirely MIT/Apache runtime. The GPL text is included in `android/app/src/main/assets/licenses/piper/`. Sherpa-ONNX v1.13.8 pins its modified eSpeak NG source to `ed530aa113046142eb5115cf2fc9157854d0ffe1`: https://github.com/csukuangfj/espeak-ng/tree/ed530aa113046142eb5115cf2fc9157854d0ffe1 . Corresponding runtime source/build recipes: https://github.com/k2-fsa/sherpa-onnx/tree/v1.13.8 . Downstream binary distributors must honour the GPL obligations for these components, including corresponding source and licence notices; Murmur's MIT source licence does not override them.

The in-app English-only package includes the ONNX voice, token/config files, model card and required English eSpeak data; it omits unrelated languages. All files are pinned and SHA-256 checked. This changes package selection, not voice weights.

Bundled runtimes, libraries, and fonts retain their original licences as listed in README.md and their upstream repositories. Pipecat is evaluated in the model guide but is not bundled or required by Murmur.
