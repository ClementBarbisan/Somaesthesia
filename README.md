# Somaesthesia

Somaesthesia is an interactive installation built with Unity. A depth sensor tracks the visitor's body while a neural network recognises their movements. Together they drive a real-time particle image, floating words and a soundtrack.

The built application is named `f_ai_lle`.

> This branch holds the Unity 2022 version. The newer Unity 6 version is on the `URPVfx` and `EN_VFX` branches, each with its own README.

## How it works

```
Depth sensor ──► Nuitrack ──► depth, colour, silhouette, skeleton ──┐
                                                                    ├──► Unity (visuals, text, sound)
Webcam ──► webcam_action_recognition.exe ──► movement labels ───────┘
                     (MMAction2)              TCP port 25001
```

- **Nobody in view:** the body is not drawn, the intensity returns to zero and only the first music track plays.
- **Someone in view:** their body is rendered from the depth image, and recognised movements appear as words on screen.
- **Movements change the intensity.** Labels are sorted into a positive and a negative list. Positive ones scoring above 60% raise the intensity (`sizeSkeleton`); negative ones scoring above 50% lower it.
- **Intensity drives everything else:** particle motion, level of detail and the crossfade between two music tracks.

## Requirements

- Windows (the launcher uses Windows APIs and `C:\` paths)
- Unity **2022.3.4f1**
- [Nuitrack](https://github.com/3DiVi/nuitrack-sdk/blob/master/doc/Install.md) runtime and a depth sensor it supports
- A webcam and an NVIDIA GPU with CUDA (recognition runs on `cuda:0`)

## Setup

1. Clone the repository with its submodule:

   ```
   git clone --recurse-submodules https://github.com/ClementBarbisan/Somaesthesia.git
   ```

2. Install the Nuitrack runtime, then activate it for your sensor.

3. Put the recognition files in place. **They are not in this repository**, and the paths are set in [LaunchProcess.cs](Somaesthesia/Assets/Scripts/LaunchProcess.cs):

   | Path | Content |
   | --- | --- |
   | `C:\webcam_action_recognition\webcam_action_recognition.exe` | Packaged recognition program |
   | `C:\<model>.py` | MMAction2 model config |
   | `C:\<model>.pth` | Trained weights |
   | `C:\<labels>.txt` | Label names, one per line |

4. In `Main.unity`, set the model and label names on the `LaunchProcess` component, without a path or extension. They are currently `faille_25012024` and `label_faille`.

5. Assign two music tracks to the audio sources in `Main.unity`. The original files are not on this branch, so the scene is silent without them.

## Running

Open the `Somaesthesia/` folder in Unity, load `Assets/Scenes/Main.unity` and press Play. Unity starts the recognition program itself. Press `Esc` to quit a build.

Unity does not stop the recognition program on exit, so close it yourself if it is still running.

## Troubleshooting

- **No movement is recognised:** check that the files above exist and that port 25001 is free.
- **No body on screen:** run Nuitrack's `AllModulesScene` to test the sensor on its own.

## Recognition model

`mmaction2/` is a [fork of MMAction2](https://github.com/ClementBarbisan/mmaction2) with a webcam demo that sends results over TCP and an example training config. [commands.txt](commands.txt) lists example commands.

The labels produced by the model must match those in the `Labels Pos` and `Labels Neg` lists of `SendSkeletonToShader`, where each one can be given a display text.

A replacement recognition program must connect to port 25001 and send these UTF-8 messages in order, waiting for Unity's `Received` reply after each one:

1. `results`
2. the number of labels
3. for each label, its name and then its score (0–100)
4. `##`

The submodule's `demo/webcam_demo.py` sends only names and scores, so it does not work with Unity as is.

## Repository layout

| Path | Content |
| --- | --- |
| `Somaesthesia/Assets/Scenes/` | `Main.unity`, the installation scene |
| `Somaesthesia/Assets/Scripts/` | Project scripts: tracking, rendering, recognition link |
| `Somaesthesia/Assets/Shaders/` | Shaders and compute shaders |
| `Somaesthesia/Assets/NuitrackSDK/`, `RealSenseSDK2.0/` | Sensor SDKs |
| `mmaction2/` | Movement recognition (submodule) |

## License

This branch is under the [MIT License](LICENSE). Third-party SDKs and assets remain under their own licenses.
