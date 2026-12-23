# blocks-assembly-video

A 64-second fullscreen audiovisual piece about [Blocks.ai](https://blocks.ai), written in ARM64 assembly for Apple Silicon Macs. The finished program is one file of under 16 KB: no assets, no samples, no engine. The picture is drawn and the music is synthesized while it runs.

## Run it

The built program, `blocks`, is included:

```sh
git clone https://github.com/tgreene/blocks-assembly-video.git
cd blocks-assembly-video
./blocks        # fullscreen, with sound; any key or click quits
```

It is not notarized by Apple. If you download the file through a browser instead of cloning, macOS will probably block it until you restore its run permission and remove the download flag:

```sh
chmod +x blocks
xattr -d com.apple.quarantine blocks
```

If you'd rather not run a binary from the internet, build it yourself. The steps are below.

## Requirements

- An Apple Silicon Mac with macOS 14 or later
- To build: Xcode or its Command Line Tools (`xcode-select --install`), which provide `clang` and `python3`

It was developed and tested on one machine, a MacBook Pro with an M1 Pro and an XDR display. Other Apple Silicon Macs should work but are untested.

## Build

```sh
./build.sh      # recreates ./blocks and prints its size; fails if it reaches 16,384 bytes
```

To work on one section, build a debug version that shows a range of seconds and prints the frame rate. The music always starts from the beginning in this mode.

```sh
./build.sh debug 24 32
./build/debug
```

## What happens

24,576 blocks, plus 8,192 smaller cubes, rearrange themselves through the whole piece.

| Time | On screen | Blocks |
|---|---|---|
| 0:00 | Don't replace your stack. | rain down into separate towers |
| 0:16 | Connect it. | are linked by arcs of light |
| 0:24 | One network. Wherever your agents run. | become the Earth |
| 0:32 | Give your agents a phone. | ripple outward like a ringing call |
| 0:40 | Block bad actors. | stream through a gate that rejects the red ones |
| 0:52 | Blocks.ai | assemble the logo |

## How it works

| File | Contents |
|---|---|
| `src/main.S` | Window, Metal setup, text, audio playback and the frame loop. Calls Cocoa directly from assembly. |
| `src/synth.S` | NEON synthesizer, sequencer, score, echo, reverb and mixdown. Renders the full track at launch. |
| `src/shader.metal` | All GPU code. Every frame depends only on the current time. |
| `tools/minify.py` | Strips comments and whitespace from the shader before it is embedded. |
| `build.sh` | Assembles, links, signs locally and packs. |

- **Not everything is assembly.** Everything on the CPU is. The shaders are Metal source, embedded in the program and compiled at launch.
- **The file is packed.** `blocks` is a two-line shell script followed by a gzipped program of about 87 KB, which it unpacks to a temporary file, runs and deletes. An ordinary arm64 Mac program can't practically fit in 16 KB because its segments sit on 16 KB boundaries.
- **Sync.** Picture and music run at 120 BPM, and the frame clock is steered by the audio device's clock.
- **HDR.** On displays that support it, highlights go up to five times brighter than standard white.

## Credits

The world map is derived from [Natural Earth](https://www.naturalearthdata.com/) (public domain). The Blocks.ai name and logo belong to their owner. The twelve cities on the globe were chosen for looks and don't represent real locations of the service.
