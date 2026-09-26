# hunspell-vi

Source: https://github.com/1ec5/hunspell-vi

Commit: `39cc647f0cf3bdfc579980a2c3aac3f6f4203fe6`

`vi.utf-8.spl` is generated from both DauCu and DauMoi dictionaries so that
Neovim accepts traditional and modern Vietnamese tone-mark placement.
The source files use Neovim-compatible region suffixes: `dc` is DauCu and
`dm` is DauMoi.

The Hunspell `MAP` entries were removed from both affix files because their
overlapping groups are invalid in Neovim. This affects suggestion ranking,
not which words are accepted.

The dictionary sources are licensed under GPL-2.0. See `LICENSE` and
`README.txt` in this directory.
