# Somaesthesia

Somaesthesia is an interactive installation built with Unity. A depth sensor tracks the visitor's body while a neural network recognises their movements. Together they drive a real-time particle image, floating words and a soundtrack.

The built application is named `f_ai_lle`.

## How it works

```
Depth sensor ──► Nuitrack ──► depth, colour, silhouette, skeleton ──┐
                                                                    ├──► Unity (visuals, text, sound)
Webcam ──► webcam_action_recognition.exe ──► movement labels ───────┘
                     (MMAction2)              TCP 127.0.0.1:25001
```

- **Nobody in view:** the visuals stop and the standby sound plays.
- **Someone in view:** their point cloud and skeleton are rendered, and recognised movements appear as words on screen.
- **Movements change the intensity.** Labels are sorted into a positive and a negative list. Positive ones raise the intensity (`sizeSkeleton`) and negative ones lower it. Only labels scoring above 40% count.
- **Intensity drives everything else:** particle behaviour, the crossfade between two music tracks and, at the top of the range, a trail of past frames.

## Requirements

- Windows (the launcher uses Windows APIs and `C:\` paths)
- Unity **6000.3.13f1**, using the Universal Render Pipeline and VFX Graph
- [Nuitrack](https://github.com/3DiVi/nuitrack-sdk/blob/master/doc/Install.md) runtime and a depth sensor it supports
- A webcam and an NVIDIA GPU with CUDA (recognition runs on `cuda:0`)
- [Git LFS](https://git-lfs.com/) for the `.mp3` files

## Setup

1. Clone the repository with its submodule:

   ```
   git lfs install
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

4. Choose the model in [model.xml](Somaesthesia/Assets/StreamingAssets/model.xml), giving names without a path or extension:

   ```xml
   <xml>
       <model>faille_vannerie</model>
       <labels>label_faille</labels>
   </xml>
   ```

## Running

Open the `Somaesthesia/` folder in Unity, load `Assets/Scenes/VFX.unity` and press Play. This is also the only scene enabled in the build settings.

Unity starts the recognition program itself and stops it on exit. In a build, press `Esc` to quit.

To change the intensity by hand, tick **Debug** on the `SendSkeletonToShader` component and use the up and down arrows. The point cloud and skeleton still need someone in front of the sensor.

## Troubleshooting

- **No movement is recognised:** read `movement_log.txt`, which holds the recognition program's output. Its full path is printed in the Unity console at launch.
- **The recognition program doesn't connect:** it tries only once, at startup, so let Unity launch it. Check that port 25001 is free.
- **No skeleton or point cloud:** run Nuitrack's `AllModulesScene` to test the sensor on its own.

## Recognition model

`mmaction2/` is a [fork of MMAction2](https://github.com/ClementBarbisan/mmaction2) with a webcam demo that sends results over TCP and an example training config. [commands.txt](commands.txt) lists example commands.

The labels produced by the model must match those in the `Labels Pos` and `Labels Neg` lists of `SendSkeletonToShader`. Each label there can have several display texts, one of which is picked at random.

A replacement recognition program must connect to `127.0.0.1:25001` and send these UTF-8 messages in order, waiting for Unity's `Received` reply after each one:

1. `results`
2. the number of labels
3. for each label, its name and then its score (0–100)
4. `##`

The submodule's `demo/webcam_demo.py` sends only names and scores, so it does not work with Unity as is.

## Repository layout

| Path | Content |
| --- | --- |
| `Somaesthesia/Assets/Scenes/` | `VFX.unity` (current) and `Main.unity` (disabled in the build) |
| `Somaesthesia/Assets/Scripts/` | Project scripts: tracking, recognition link, image trail |
| `Somaesthesia/Assets/Shaders/`, `Vfx/` | Shaders and VFX Graph effects |
| `Somaesthesia/Assets/NuitrackSDK/`, `RealSenseSDK2.0/` | Sensor SDKs |
| `mmaction2/` | Movement recognition (submodule) |

## License

This project is under [Creative Commons Attribution 4.0](LicenseCC4.0.txt). Third-party SDKs, assets and music remain under their own licenses.
