# Third-party notices

This notice covers components bundled with or vendored into Chancel.

## Vendored Dart packages

- `packages/media_kit` — MIT License. Full text in `packages/media_kit/LICENSE`.
- `packages/desktop_multi_window` — Apache License 2.0. Full text in `packages/desktop_multi_window/LICENSE`.

## Bundled fonts (`assets/google_fonts/`)

Fonts are redistributed under their upstream licenses. License texts are
available at the URLs below.

| Family | License |
| --- | --- |
| Fira Code | SIL Open Font License 1.1 — https://scripts.sil.org/OFL |
| Inter | SIL Open Font License 1.1 — https://scripts.sil.org/OFL |
| Merriweather | SIL Open Font License 1.1 — https://scripts.sil.org/OFL |
| Montserrat | SIL Open Font License 1.1 — https://scripts.sil.org/OFL |
| Noto Sans | SIL Open Font License 1.1 — https://scripts.sil.org/OFL |
| Outfit | SIL Open Font License 1.1 — https://scripts.sil.org/OFL |
| Roboto | Apache License 2.0 — https://www.apache.org/licenses/LICENSE-2.0 |

## Bundled embedding model

`assets/data/model_quantized.onnx` and `assets/data/vocab.txt` are an int8
export and vocabulary derived from [`thenlper/gte-small`](https://huggingface.co/thenlper/gte-small),
which is distributed under the MIT License:

> Copyright (c) 2023 the gte-small authors (Alibaba DAMO Academy)
>
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in
> all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

## Content

- `assets/data/bible_translations.db` contains KJV and ASV text only (public domain).
- `assets/data/worship_songs.db` is a metadata-only catalog (titles and artists); it contains no lyrics.
- Some public-domain hymn texts remain as editor bootstrap content in `lib/services/song_engine.dart`.

Licensing for extension content is the responsibility of the extension author;
Chancel does not bundle extension content.
