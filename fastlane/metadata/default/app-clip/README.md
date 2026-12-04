# App Clip default experience

The `update_app_clip_default_experience_on_app_store_connect` lane uploads the contents of this folder to the
App Clip default experience on App Store Connect. Every localization gets the same English text and image.

- `subtitle.txt`: the App Clip card subtitle, at most 56 characters. The lane trims surrounding whitespace.
- `header.png` (or `header.jpg`/`header.jpeg`): the App Clip card header image, 1800 × 1200 pixels, RGB, without
  transparency.

The card's button is always **Play** (`PLAY`).

`deliver` ignores this folder: in `default/` it only reads the metadata files it knows by name, such as `subtitle.txt`.

See [Offer a default App Clip experience](https://developer.apple.com/help/app-store-connect/offer-app-clip-experiences/offer-a-default-app-clip-experience/).
