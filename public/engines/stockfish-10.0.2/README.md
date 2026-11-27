# Stockfish 10 (WebAssembly, single-threaded)

`stockfish.js` and `stockfish.wasm` are unmodified files from the
[`stockfish` npm package, version 10.0.2](https://www.npmjs.com/package/stockfish/v/10.0.2)
(Stockfish.js by Nathan Rugg and Chess.com), a WebAssembly build of the
[Stockfish](https://stockfishchess.org) chess engine.

Stockfish is free software licensed under the GNU General Public License,
version 3 — see `COPYING.txt`. Source code:

- Stockfish.js: https://github.com/nmrugg/stockfish.js
- Stockfish: https://github.com/official-stockfish/Stockfish

SHA-256:

```
e9efe5d7758f51784a565db0c490082069d6986c3a7652d23b9241b7e00aef16  stockfish.js
782f305b7925d9c135317031e1710227184cd7e14255e87a9f98425141caa962  stockfish.wasm
```

The directory name carries the version so these files can be cached forever;
to upgrade, add a new directory and update `ChessHelper::STOCKFISH_URL`.
