# Third-Party Assets

This document records third-party software, assets, libraries, tools, and other materials included in, distributed with, or otherwise shipped as part of this project.

Every third-party asset that ships with the game or is included in a distributed project template must be documented here with its source, applicable license, and relevant usage restrictions.

For each asset, retain the following records where applicable:

- Original source URL and creator/publisher name.
- Exact version or edition used.
- Applicable license and a copy archived at the time of acquisition.
- Original purchase receipt or proof of acquisition.
- Commercial-use permissions and restrictions.
- Attribution and redistribution requirements.
- Any restrictions concerning modification, sublicensing, transfer, or distribution to another company.
- Date the license was last verified.

Do not assume that an asset is free for commercial use simply because it is freely downloadable.

## Development-Only Materials

Development tools, AI-assistant guides (agent skills), local automation scripts, and other materials that never ship with the project are not required to appear in this inventory.

Such materials must still comply with their respective licenses. Preserve required license texts and attribution notices alongside the relevant files or in their designated documentation.

Only shipped materials need an entry in this inventory or a reference from the applicable third-party notices.

## Commercial and Corporate Use

Pay particular attention to assets intended for use in commercial releases or future transfer to another company.

Verify that the applicable license permits the intended commercial exploitation, modification, redistribution, and any necessary transfer or sublicensing.

A license that permits personal or individual commercial use does not automatically permit assignment or sublicensing to another legal entity.

If a license does not clearly permit the intended use, obtain written permission from the rights holder before distribution.

## Inventory

| Asset | Source | License | Version | Notes |
| --- | --- | --- | --- | --- |
| Godot Engine | <https://godotengine.org> | MIT; see the [license](https://godotengine.org/license/) and [compliance guidance](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html) | See `.godot-version` | Commercial use permitted. Include required notices in the game's credits or distribution materials. |
| Project icon (`icon.svg`) | Created by Krzysztof Kowalczyk | [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/) (public-domain dedication); no attribution required | no versioned release | Lives in `icon.svg`. |
| Menu music (`audio/background.wav`) | [Loading Screen Loop](https://opengameart.org/content/loading-screen-loop) by Brandon Morris | [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/) (public-domain dedication); no attribution required | no versioned release | Looped on the Music bus when the main scene starts through `audio/audio_manager.gd`. |
| UI click (`audio/click.wav`) | [Click Sound](https://opengameart.org/content/click-sound) by [curato](https://opengameart.org/users/curato) | [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/) (public-domain dedication); no attribution required | no versioned release | Lives in `audio/audio_manager.gd`. |
| Original artwork, models, textures, and audio | Created by `<AUTHOR_NAME>` | Original work, all rights reserved; see `COPYRIGHT.md` | not applicable (N/A) | Only applies to entirely original work. Document any third-party components separately. |

## Not Yet Included

The following categories must be reviewed and documented if introduced into the project:

- Third-party SDKs and libraries.
- Godot plugins and addons.
- Marketplace assets and purchased content.
- Fonts and typography.
- Music and sound effects.
- Textures, models, animations, and other artwork.
- External APIs and services where applicable.
- Any other third-party material included in a distributed build or template.

Committed dev-only test tooling (GdUnit4 under `addons/gdUnit4/`, license kept beside its files) never ships and needs no row above. The first-party dev console under `addons/dev_console/` (author in its `plugin.cfg`, MIT license kept beside its files) is original dev-only tooling and likewise never ships.

Do not add an asset to the project for commercial distribution until its applicable license and usage permissions have been reviewed.

## License Copies and Records

Maintain archived copies of applicable license texts and supporting documentation in the repository.

Suggested records, kept beside the assets they cover:

- Individual third-party license files.
- Other relevant permission documents.

The Godot Engine license text needs no archived copy in this template; use the
linked license and compliance guidance above when preparing the game's
credits or distribution materials.

Public-domain dedications (CC0 1.0 Universal) need no archived copy or receipt: the dedication requires no attribution and free downloads produce no receipt, so the inventory row's source and license links are the complete record.

Keep purchase receipts and private contractual documents in a secure location rather than publishing confidential information in a public repository.

## Distribution and Attribution

Before distributing the game or project template, verify that all applicable third-party licensing requirements are satisfied.

The in-game credits screen and/or accompanying distribution documentation must include the copyright notices, attribution statements, license texts, and other notices required by the applicable licenses.

A hyperlink alone must not be assumed sufficient where a license requires the actual license text or copyright notice.

The Godot Engine licensing information is available at:

<https://godotengine.org/license/>

Godot's official license compliance documentation is available at:

<https://docs.godotengine.org/en/stable/about/complying_with_licenses.html>

---

This document serves as the project's third-party asset origin and license-compliance record. It should be updated whenever third-party materials are added, removed, replaced, or upgraded.
