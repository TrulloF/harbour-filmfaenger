# Filmfänger

A video downloader for Sailfish OS (`harbour-filmfaenger`) based on [yt-dlp](https://github.com/yt-dlp/yt-dlp). Finished videos play in the video player [Flimmer](https://github.com/TrulloF/harbour-flimmer).

Filmfänger is a fork of [Vodman](https://github.com/jgressmann/harbour-vodman) by Jean Gressmann. Changes against Vodman:

- yt-dlp comes from its daily builds on GitHub (checked against the SHA-256 digest of the release) and is updated from the settings.
- Separate video and audio streams are merged with the system ffmpeg (`ffmpeg-tools`).
- Optional [Deno](https://deno.com) download for YouTube's JavaScript challenges, which makes all formats available.
- Cookies from the Sailfish Browser or a cookies.txt file.
- Playlists and channels: choose the videos of a list.
- Download queue for links and lists; the number of parallel downloads is in the settings (default 2).
- Formats the phone decodes in hardware are preferred.
- Link field on the main page, for links that are typed or pasted.
- Share target: share a link from the browser to the app.
- German translation, new icon, fixes for Sailfish OS 5.

Internal names (`src/vodman-app`, `src/vodman-lib`, QML modules `Vodman`) were kept to stay close to upstream.

Please respect copyright and the terms of the sites you download from.

## Build

Sailfish SDK, target `SailfishOS-5.2.0.23-aarch64`:

```
sfdk build
```

## License

MIT (see `COPYING`): Copyright © 2018-2022 Jean Gressmann, changes © 2026 TrulloF. yt-dlp (Unlicense) and Deno (MIT) are downloaded at run time and are not part of the package; `COPYING.youtube-dl` and `COPYING.yt-dlp` are their license texts.

Translations: Swedish by Åke Engelbrektson, Chinese by dashinfantry, French, German and the original English texts by Jean Gressmann (Vodman), German additions by TrulloF.
