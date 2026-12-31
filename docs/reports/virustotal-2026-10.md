# VirusTotal check — 2026-10-11 11:41

- **clean**: 209
- **few**: 30
- **ALERT**: 5
- **toobig**: 12
- **queued**: 0
- **unknown**: 0

`few` = 1–2 engines flagged it (usually false positives on installers/packers); `ALERT` = 3 or more engines; `toobig` = over VirusTotal's 650 MB upload limit and unknown to it (checked against the official hash only).

### few: LibreOffice
- File: `packages/TheDocumentFoundation.LibreOffice/LibreOffice_26.8.1.1_Machine_X64_msi_en-US.msi` · [VirusTotal](https://www.virustotal.com/gui/file/c6298b10cfa1748bcbedad94c62ce771e240e5021bfd6d7a967cd571b04b5312)
- 1 malicious, 0 suspicious, 40 undetected (scan of 2026-10-10)
  - TrendMicro-HouseCall: HEUR_NAMETRICK.D

### few: NAPS2
- File: `packages/Cyanfish.NAPS2/NAPS2_8.4.1_X64_msix_en-US.msix` · [VirusTotal](https://www.virustotal.com/gui/file/77a00bb0ffa801aa86941b4a99cafd068dd51442855a0da61381eb33632e7b83)
- 1 malicious, 0 suspicious, 60 undetected (scan of 2026-10-10)
  - Bkav: W32.Malware.3FF5B451

### few: Xournal++
- File: `packages/Xournal++.Xournal++/Xournal++_1.3.8_Machine_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/0524a354a2c2c680e9c4b3817a3fc9284b1e60760bac1a74c562701a4e355637)
- 1 malicious, 0 suspicious, 64 undetected (scan of 2026-10-10)
  - Trapmine: malicious.moderate.ml.score

### few: Celestia
- File: `packages/Celestia.Celestia/Celestia_1.6.4_Machine_X86_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/76413c25dfea4bf096cc371fa8d7856815725ae1617a5e3e0a7f2dcc170a08b8)
- 1 malicious, 0 suspicious, 70 undetected (scan of 2026-10-04)
  - APEX: Malicious

### few: Klavaro
- File: `packages/FelipeEFdeCastro.Klavaro/Klavaro_3.13_Machine_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/6d65d5671b03b4500b14edecf8eb37dd6ad6744b290385a3980172abb3b4ade1)
- 1 malicious, 0 suspicious, 69 undetected (scan of 2026-09-16)
  - APEX: Malicious

### few: AutoHotkey
- File: `packages/AutoHotkey.AutoHotkey/AutoHotkey_2.0.30_Machine_X64_exe_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/ecfb26b4cc90cd1e5440ed491cde486e728541d63f3a4c24159e8ddae77ab772)
- 2 malicious, 0 suspicious, 68 undetected (scan of 2026-10-11)
  - APEX: Malicious
  - Trapmine: malicious.high.ml.score

### few: NSIS
- File: `packages/NSIS.NSIS/Nullsoft Install System_3.13_Machine_X86_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/db9a1038bbc0e53fef24f423fd609979bd578e942f1be1198db186d1c42652a3)
- 1 malicious, 0 suspicious, 70 undetected (scan of 2026-10-06)
  - APEX: Malicious

### toobig: Ollama
- File: `packages/Ollama.Ollama/Ollama_0.40.2_User_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/e78ea4ffc8fdc1a0bbcb4f8404c7ee1bd0898ed3a65d9cc08d79eb2235cd5a9e)

### ALERT: WezTerm
- File: `packages/wez.wezterm/WezTerm_20240203-110809-5046fc22_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/35a6ec0eff7aa65e3987f14223bfb9df831eaab2964eb441ed6cad4356d252ff)
- 3 malicious, 0 suspicious, 67 undetected (scan of 2026-10-10)
  - VirIT: Trojan.Win32.DelphGen.GVJ
  - VBA32: Adware.Generic
  - MaxSecure: Trojan.Malware.234053035.susgen

### few: x64dbg
- File: `packages/x64dbg.x64dbg/x64dbg_2026.05.27_X64_portable_en-US.zip` · [VirusTotal](https://www.virustotal.com/gui/file/d41966dfc5b435a372798245300ca0ab7bb8e48bdbf48512c6fb20fcca427697)
- 1 malicious, 0 suspicious, 55 undetected (scan of 2026-10-10)
  - Jiangmin: AdWare.Burden.hth

### few: Zed
- File: `packages/ZedIndustries.Zed/Zed_1.23.2_Machine_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/e843b176b86d3df7c5816cdd7952cd21b551f88d8806aaef3189ae274d1b0d6d)
- 1 malicious, 0 suspicious, 63 undetected (scan of 2026-10-10)
  - Gridinsoft: Trojan.Win32.Agent.dd!n

### toobig: Android Studio
- File: `packages/Google.AndroidStudio/Android Studio_2026.2.1.8_Machine_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/4c26f92e0e78adb1381c9a76597dbd5f6bce13d2ff2bf88cd2b57d425d685f3d)

### toobig: MongoDB
- File: `packages/MongoDB.Server/MongoDB_9.0.2_Machine_X64_wix_en-US.msi` · [VirusTotal](https://www.virustotal.com/gui/file/4b13e5e9de98e9ccf6e5589031e6ff969ef9193916d55b6b4b89edf60511f189)

### few: Caesium
- File: `packages/SaeraSoft.CaesiumImageCompressor/Caesium Image Compressor_2.8.5_Machine_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/ad8f3666fe79a9dbcade28c065abcc89e73082a678652a9b17a3b23016df8498)
- 1 malicious, 0 suspicious, 70 undetected (scan of 2026-09-27)
  - APEX: Malicious

### few: darktable
- File: `packages/darktable.darktable/darktable_5.6.2_Machine_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/7f7a1eabcd0a1b548dcfacac842c8203fc85a4175697fb09f90bb891c8931edd)
- 1 malicious, 0 suspicious, 64 undetected (scan of 2026-10-10)
  - Trapmine: suspicious.low.ml.score

### ALERT: Inkscape
- File: `packages/Inkscape.Inkscape/Inkscape_1.4.4_Machine_X64_wix_en-US.msi` · [VirusTotal](https://www.virustotal.com/gui/file/2fa033e95113ae83d6430b2479e7e63e4266d0632a5b03f99ee3db9360e3b8b8)
- 3 malicious, 0 suspicious, 42 undetected (scan of 2026-10-10)
  - TrendMicro-HouseCall: HEUR_NAMETRICK.D
  - TrendMicro: HEUR_NAMETRICK.D
  - alibabacloud: Trojan

### few: OpenToonz
- File: `packages/DWANGO.OpenToonz/OpenToonz_1.8.0_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/bd678a03d2725522346bf5a055a7bc44ded6537957efb0026bfd875d3ac061d0)
- 2 malicious, 0 suspicious, 67 undetected (scan of 2026-10-10)
  - APEX: Malicious
  - Trapmine: suspicious.low.ml.score

### few: Synfig Studio
- File: `packages/Synfig.SynfigStudio/SynfigStudio-1.5.5-2026.03.15-win64-79bf7.exe` · [VirusTotal](https://www.virustotal.com/gui/file/065793c39c42ac9b45ed51060b3ecb2e386c413a669ff08aaf2bfc566dbc38bf)
- 1 malicious, 0 suspicious, 66 undetected (scan of 2026-09-27)
  - Varist: W64/Raktu.D.gen!Eldorado

### toobig: Affinity
- File: `packages/Canva.Affinity/Affinity_3.3.1.4940_X64_msix_en-US.msix` · [VirusTotal](https://www.virustotal.com/gui/file/c598f40af2ec06a1ad7f4280fae1d68a5f2c16d10c7c649e48059370a158f98d)

### toobig: Buzz
- File: `packages/ChidiWilliams.Buzz/Buzz_1.4.4_Machine_X64_inno_en-US.zip` · [VirusTotal](https://www.virustotal.com/gui/file/4006ea246e7401dd1c1392ed24d65c0ae27dc2840207494bf240adfebbf37aa1)

### few: MKVToolNix
- File: `packages/MoritzBunkus.MKVToolNix/MKVToolNix_102.0.0_Machine_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/aebd61c359457a05629362e46567d75a04ea0ae2797d1ea5af719e94f8fdfbd5)
- 1 malicious, 0 suspicious, 68 undetected (scan of 2026-10-10)
  - APEX: Malicious

### toobig: KiCad
- File: `packages/KiCad.KiCad/KiCad_10.0.6_Machine_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/9e24dc47119f7c472128c2f293c5e3f35569274a44c905e60a7514d47c16ce48)

### few: OpenSCAD
- File: `packages/OpenSCAD.OpenSCAD/OpenSCAD_2021.01_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/fbe1e590e1af2af863f5d92bd263eb4644d0ee29352e3ab566366e87a8f6ed12)
- 2 malicious, 0 suspicious, 69 undetected (scan of 2026-10-10)
  - TrendMicro: HEUR_NAMETRICK.D
  - TrendMicro-HouseCall: HEUR_NAMETRICK.D

### few: Qucs-S
- File: `packages/TheQucsTeam.Qucs-S/Qucs-S_26.1.1_Machine_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/98d4da0cb43fa657660dd28e762f141309343d52d69ad11b59d8e219c790bbcf)
- 1 malicious, 0 suspicious, 67 undetected (scan of 2026-09-15)
  - APEX: Malicious

### few: LocalSend
- File: `packages/LocalSend.LocalSend/LocalSend_1.18.2_Machine_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/f53856750ad087a17b996309171262fa7d89071c350e0dc5df6530f34dd8a2ae)
- 1 malicious, 0 suspicious, 70 undetected (scan of 2026-10-02)
  - APEX: Malicious

### few: Syncthing (SyncTrayzor)
- File: `packages/SyncTrayzor.SyncTrayzor/SyncTrayzor_1.1.29.0_Machine_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/bd9631c18b6b0bede73fdb80481784d2e21820e9dbb1d3d7f1b98b5d89745209)
- 1 malicious, 0 suspicious, 67 undetected (scan of 2026-09-08)
  - Trapmine: malicious.high.ml.score

### few: BleachBit
- File: `packages/BleachBit.BleachBit/BleachBit_6.0.4_Machine_X86_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/c4cd6bb1f4b163dc28b13cef2995423de69e6776f16387f54943dcc6e7267a6d)
- 1 malicious, 0 suspicious, 69 undetected (scan of 2026-10-10)
  - Gridinsoft: Trojan.Win32.Gen.cl

### few: simplewall
- File: `packages/Henry++.simplewall/simplewall_3.8.7_Machine_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/1864b3e2830c5ffadefb01a25d0aedba36a9acbdb8f257a722718b0b1d1aa144)
- 2 malicious, 0 suspicious, 69 undetected (scan of 2026-10-09)
  - APEX: Malicious
  - Trapmine: suspicious.low.ml.score

### few: Bulk Crap Uninstaller
- File: `packages/Klocman.BulkCrapUninstaller/BCUninstaller_6.3.0.0_Machine_X86_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/d89c81f4dd029b4862fc6261262a4a9851a6948827af3e55d54e9a8c53b13d88)
- 1 malicious, 0 suspicious, 70 undetected (scan of 2026-10-11)
  - APEX: Malicious

### few: Open-Shell
- File: `packages/Open-Shell.Open-Shell-Menu/Open-Shell_4.4.198_Machine_X64_exe_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/a4d2d4459de55b5e962ba2a14f7bb794170511649138173dfa72949837b48c3f)
- 2 malicious, 0 suspicious, 67 undetected (scan of 2026-10-10)
  - Trapmine: malicious.high.ml.score
  - MaxSecure: Trojan.Malware.300983.susgen

### ALERT: System Informer
- File: `packages/WinsiderSS.SystemInformer/System Informer_4.0.26241.138_Machine_Neutral_exe_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/ceb46bc42cd9993a3a8e9e7002d1f1715e3d2a077d5226d72612e2b8578e51eb)
- 3 malicious, 0 suspicious, 63 undetected (scan of 2026-10-10)
  - Elastic: malicious (moderate confidence)
  - Kaspersky: not-a-virus:HEUR:RiskTool.Win32.ProcHack.gen
  - MaxSecure: Trojan.Malware.328990322.susgen

### few: Twinkle Tray
- File: `packages/xanderfrangos.twinkletray/Twinkle Tray_1.17.2_User_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/04714c95945304e2dbb92e587cf062667ef653efa19f9c28db2c80225aa08136)
- 1 malicious, 0 suspicious, 67 undetected (scan of 2026-10-05)
  - Kingsoft: Win32.Troj.injector.v

### few: Ventoy
- File: `packages/Ventoy.Ventoy/Ventoy_1.1.17_X64_portable_en-US.zip` · [VirusTotal](https://www.virustotal.com/gui/file/d250e97a7595fdac4f97debc630d7a8da942319274a76cb32384596b659dbaeb)
- 1 malicious, 0 suspicious, 64 undetected (scan of 2026-10-10)
  - MaxSecure: Trojan.Malware.300983.susgen

### few: Sysinternals Suite
- File: `packages/Microsoft.Sysinternals.Suite/Sysinternals Suite_2026-09-10_X64_portable_en-US.zip` · [VirusTotal](https://www.virustotal.com/gui/file/e1c73a31b575c9cb216a94484a5b162bd585deb8bd1a8775c8103ced39cc67ce)
- 2 malicious, 0 suspicious, 60 undetected (scan of 2026-10-11)
  - Sangfor: HackTool.Win64.PsExec.uwccg
  - Sophos: PsExec (PUA)

### few: TeraCopy
- File: `packages/CodeSector.TeraCopy/TeraCopy_4.0.3.2_Machine_X64_exe_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/c1a7d43f85f109c663eb57b9a3bfd03f12f27f70d3472c52b5f6d77c537c9547)
- 1 malicious, 0 suspicious, 70 undetected (scan of 2026-10-10)
  - Zillya: Trojan.DLLhijack.Win32.35

### few: WizTree
- File: `packages/AntibodySoftware.WizTree/WizTree_4.33_Machine_X64_inno_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/3c56dfc08f06c58b9a9133a137c8559e016749e1605cf81e1b1d6b1deead2ff1)
- 1 malicious, 0 suspicious, 70 undetected (scan of 2026-10-10)
  - VBA32: Adware.Win32.NetworkGeneric

### few: TestDisk & PhotoRec
- File: `packages/CGSecurity.TestDisk/TestDisk_7.3_X64_portable_en-US.zip` · [VirusTotal](https://www.virustotal.com/gui/file/d96e326be57eaea5408ae6ead59802890632b76e4eb82298cf2f9854b7702cc4)
- 1 malicious, 0 suspicious, 66 undetected (scan of 2026-10-09)
  - VirIT: Trojan.Win32.Vundo.FQ

### toobig: GPT4All
- File: `packages/nomic.gpt4all/GPT4All_3.10.0_X64_exe_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/e284f2d72cf0026dc49c3dce8b5f1a19c088737b36e37bc8e0d48b668926ef52)

### few: LM Studio
- File: `packages/ElementLabs.LMStudio/LM Studio_0.4.26+4_Machine_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/6d307bc8c4c9fc92d4cb18508b4919beb1a76d2174165a95bef9e13b11317be9)
- 1 malicious, 0 suspicious, 47 undetected (scan of 2026-10-10)
  - APEX: Malicious

### toobig: 0 A.D.
- File: `packages/WildfireGames.0AD/0 A.D._0.28.0_User_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/9b5e1a16d4e0df9c84e052f56fb75da69518d5634c88d2b38db69baee63c16a1)

### ALERT: Heroic Games Launcher
- File: `packages/HeroicGamesLauncher.HeroicGamesLauncher/Heroic_2.22.3_X64_portable_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/9425ff65c16aa67338248bdad29342f766c216b95e12e762483d53f521698ea5)
- 4 malicious, 0 suspicious, 54 undetected (scan of 2026-10-08)
  - Ikarus: Trojan.Win64.Krypt
  - Varist: W64/Agent.LJK.gen!Eldorado
  - Google: Detected
  - VBA32: Trojan.Wacatac

### toobig: SuperTuxKart
- File: `packages/SuperTuxKart.SuperTuxKart/SuperTuxKart_1.5_Machine_X64_nullsoft_en-US.exe` · [VirusTotal](https://www.virustotal.com/gui/file/a1260ebb73dd9da13ec3e37f526f29e494b3b66c00c05fd70767b30a4497d95e)

### few: SDIO: DP_LAN_Realtek-NT_26081.7z
- File: `drivers/SDIO/drivers/DP_LAN_Realtek-NT_26081.7z` · [VirusTotal](https://www.virustotal.com/gui/file/579dc81d7a610d6ce530beddbc83fd3357df084c54a36eb5c479f92cd02d5819)
- 1 malicious, 0 suspicious, 44 undetected (scan of 2026-10-11)
  - VBA32: SigCompromised.RealtekSemiconductorCorp

### toobig: SDIO: DP_Sound_Intel_26082.7z
- File: `drivers/SDIO/drivers/DP_Sound_Intel_26082.7z` · [VirusTotal](https://www.virustotal.com/gui/file/026bad4f7143ee27850a3f7da0a29ea2d1a055d526e11e9f1b8847e4ea8db18f)

### toobig: SDIO: DP_Sound_Others_26082.7z
- File: `drivers/SDIO/drivers/DP_Sound_Others_26082.7z` · [VirusTotal](https://www.virustotal.com/gui/file/affc95501a9156fa89a651e72ba9582d739d5b1909654e6d733432cc31f986ba)

### toobig: SDIO: DP_WLAN-WiFi_26082.7z
- File: `drivers/SDIO/drivers/DP_WLAN-WiFi_26082.7z` · [VirusTotal](https://www.virustotal.com/gui/file/148c3234dd52e9edd7b065148ae7a593398ee8fde976db664a17f71368e24528)

### ALERT: Free Toolkit launcher
- File: `Start.exe` · [VirusTotal](https://www.virustotal.com/gui/file/dd47311625774ebd8ae782c5175ef0caacc8098f7dc11f250d6a113c05976b2d)
- 6 malicious, 0 suspicious, 64 undetected (scan of 2026-10-11)
  - Bkav: W32.Malware.AA75FCFE
  - Malwarebytes: MachineLearning/Anomalous.100%
  - SentinelOne: Static AI - Suspicious PE
  - Trapmine: malicious.high.ml.score
  - Kingsoft: malware.kb.c.962
  - APEX: Malicious

