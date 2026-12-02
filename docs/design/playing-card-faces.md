# Playing card faces

The vector paths are original artwork created for this repository. No imported
deck images, fonts, or third-party art are used. The repository license applies.

`scripts/prepare-card-faces.py` generates identical SVGs for the browser and the
native asset catalog. Run the browser build before generating the Xcode project,
as required for the existing embedded controller bundle. Numbered faces use a
large ace pip or conventional poker pip positions, with inverted pips in the
lower half. Illustrated courts feature a jack with a spear, a queen with a
flower, and a king with a sword. The joker features a jester with a star staff.

Both clients use the same stable artwork ID, such as `hearts-7`. The four joker
cards all use the same illustrated face because the existing deck and network
protocol treat them as identical copies. There is no new joker identity or
gameplay state.
