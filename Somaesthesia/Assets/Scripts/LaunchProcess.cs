using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Xml;
using UnityEngine;
using Debug = UnityEngine.Debug;

public class LaunchProcess : MonoBehaviour
{
    [DllImport("user32.dll")] static extern uint GetActiveWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hWnd); 
    // Start is called before the first frame update
    private IntPtr windowUnity;
    Process pr = new Process();
    [SerializeField] private string _nameFile = "model.xml";
    [SerializeField] private string _nameProcess = "tanet_imagenet-pretrained-r50_8xb8-dense-1x1x8-100e_kinetics400-rgb";
    [SerializeField] private string _nameLabels = "label_map_k400";
    [SerializeField] private bool image;
    private StreamWriter outputStream;
    private bool _launched;
    private volatile bool _quitting;

    // Called by ReceiveLabelsValue once its TCP listener is running: the exe connects to
    // port 25001 only once, right at startup, so launching it earlier makes it run without Unity.
    public void Launch()
    {
        if (_launched) return;
        _launched = true;
        // Writing to the root of C:\ is denied without admin rights, which aborted OnEnable before the launch.
        string logPath = Path.Combine(Application.persistentDataPath, "movement_log.txt");
        outputStream = new StreamWriter(logPath) { AutoFlush = true };
        Debug.Log("LaunchProcess log: " + logPath);
        XmlDocument doc = new XmlDocument();
        doc.Load(Application.streamingAssetsPath + "\\" + _nameFile);
        XmlNode node = doc.FirstChild;
        _nameProcess = node.SelectSingleNode("model").InnerText;
        _nameLabels = node.SelectSingleNode("labels").InnerText;
        windowUnity = (IntPtr) GetActiveWindow();
       
        ProcessStartInfo prs = new ProcessStartInfo();
        prs.FileName = "C:\\webcam_action_recognition\\webcam_action_recognition.exe";
        prs.WorkingDirectory = Path.GetDirectoryName(prs.FileName);
        prs.UseShellExecute = false;
        prs.Arguments =
            "C:\\" + _nameProcess + ".py" +
            " C:\\" + _nameProcess + ".pth" +
            " C:\\" + _nameLabels + ".txt --device cuda:0";
        if (image)
        {
            prs.Arguments += " --image True";
        }

        prs.RedirectStandardError = true;
        prs.RedirectStandardOutput = true;
        pr.ErrorDataReceived += new DataReceivedEventHandler((sender, e) =>
        {
            if (!String.IsNullOrEmpty(e.Data))
            {
                outputStream.WriteLine(e.Data);
            }
        });
        pr.OutputDataReceived += new DataReceivedEventHandler((sender, e) =>
        {
            if (!String.IsNullOrEmpty(e.Data))
            {
                outputStream.WriteLine(e.Data);
            }
        });
        pr.StartInfo = prs;

        ThreadStart ths = new ThreadStart(() =>
        {
            try
            {
                pr.Start();
                pr.BeginOutputReadLine();
                pr.BeginErrorReadLine();
                pr.WaitForExit();
                if (!_quitting) Debug.LogWarning("Movement process exited with code " + pr.ExitCode);
            }
            catch (Exception ex)
            {
                if (!_quitting) Debug.LogError("Failed to launch " + prs.FileName + ": " + ex.Message);
            }
            finally
            {
                pr.Close();
                outputStream.Close();
            }
        });
        Thread th = new Thread(ths);
        th.Start();
        StartCoroutine(ForegroundWindow());
    }

    private IEnumerator ForegroundWindow()
    {
        yield return new WaitForSeconds(2f);
        SetForegroundWindow(windowUnity);
    }

    private void OnApplicationQuit()
    {
        _quitting = true;
        // Close() only releases the handle; kill the exe so it frees the webcam for the next run.
        try
        {
            if (pr != null && !pr.HasExited) pr.Kill();
        }
        catch (InvalidOperationException) { } // process never started or already closed
        pr?.Close();
        outputStream?.Close();
    }
}
