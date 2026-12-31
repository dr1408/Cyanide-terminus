#!/usr/bin/env python3
"""Static contract for the staged JInSB app-engine integration boundary."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
backend_h = (ROOT / "Cyanide/tweaks/JinSBAppBackend.h").read_text()
backend_m = (ROOT / "Cyanide/tweaks/JinSBAppBackend.m").read_text()
targets_h = (ROOT / "Cyanide/tweaks/JinSBAppTargets.h").read_text()
targets_m = (ROOT / "Cyanide/tweaks/JinSBAppTargets.m").read_text()
lifecycle_h = (ROOT / "Cyanide/tweaks/JinSBAppLifecycle.h").read_text()
lifecycle_m = (ROOT / "Cyanide/tweaks/JinSBAppLifecycle.m").read_text()
pkg_h = (ROOT / "Cyanide/installer/Package.h").read_text()
catalog = (ROOT / "Cyanide/installer/PackageCatalog.m").read_text()
detail = (ROOT / "Cyanide/installer/PackageDetailViewController.m").read_text()
repo = (ROOT / "Cyanide/tweaks/RepoTweaks.m").read_text()
repo_h = (ROOT / "Cyanide/tweaks/RepoTweaks.h").read_text()
sources_view = (ROOT / "Cyanide/installer/SourcesViewController.m").read_text()
package = (ROOT / "Cyanide/installer/Package.m").read_text()
package_queue = (ROOT / "Cyanide/installer/PackageQueue.m").read_text()
duo_io = (ROOT / "Cyanide/terminus/sources/krw/duo_worker_io.m").read_text()
duo_session = (ROOT / "Cyanide/kexploit/terminus_duo_selftest.m").read_text()
manager = (ROOT / "Cyanide/tweaks/JinSBAppEngine/JinSBAppEngineManager.m").read_text()
engine_header = (ROOT / "Cyanide/tweaks/JinSBAppEngine/Engine1/AppEngine1.h").read_text()
default_source = json.loads((ROOT / "Cyanide/default_source.json").read_text())

for field in (
    "o_task_proc", "i_task_threads", "i_task_space", "i_space_table",
    "i_port_receiver", "i_proc_name", "i_th_options", "i_th_kstack",
    "i_th_jop", "i_th_excinfo", "i_th_tro", "i_th_mutex", "i_th_ctid",
    "i_tro_actions",
):
    assert field in backend_h

assert "RCDemoResolveTarget" in backend_m
assert "RCDemoCurrentLayout" in backend_m
assert "terminus_backend_kwrite64_exact" in backend_m
assert "0x2000" in backend_m  # task/proc same-allocation sanity bound
assert "jop_pid deferred to JInSB live discovery" in backend_m
assert "app-engine only" in backend_m
assert "inj_discover()" in backend_m
assert "JinSBAppListTargets" in targets_h
assert "allInstalledApplications" in targets_m
assert "applicationWithBundleIdentifier:" in targets_m
assert "applicationProxyForIdentifier:" in targets_m
assert "r_release(identifier)" in targets_m
assert "selected target" in targets_m
assert "r_free(identifier)" not in targets_m
assert "SIGSTOP" not in targets_m and "kill(" not in targets_m
assert "JinSBAppPrepareTarget" in lifecycle_h
assert "JinSBAppResolveInjectionLayout" not in lifecycle_m
assert "pre-launch duplicate resolver" in lifecycle_h
assert "target offsets are discovered by JInSB" in (ROOT / "Cyanide/tweaks/JinSBAppEngine/Shared/JinSBAppKernelAdapter.m").read_text()
assert "only the changed packages should be rerun" in repo
assert "scopedPending && !tweakPending" in repo
assert "target app is missing bundle/container/executable paths" in lifecycle_m
assert "appBundleIdentifier" in pkg_h
assert "pkg.appBundleIdentifier" in catalog
assert 'badgeWithText:@"APP"' in detail
assert "pkg.appBundleIdentifier" in sources_view
assert "pkg.isAppTweak" in sources_view

packages = {p["id"]: p for p in default_source["packages"]}
assert set(packages) == {
    "com.34306.cleardock",
    "com.34306.fbpluslite",
    "com.34306.labelfade",
    "com.34306.nopagedots",
    "com.34306.tiktoklite",
    "com.34306.xlite",
    "com.34306.youtubelite",
}
assert packages["com.34306.fbpluslite"]["app"] == "com.facebook.Facebook"
assert packages["com.34306.tiktoklite"]["app"] == "com.ss.iphone.ugc.Ame"
assert packages["com.34306.xlite"]["app"] == "com.atebits.Tweetie2"
assert packages["com.34306.youtubelite"]["app"] == "com.google.ios.youtube"
assert "kRepoTweaksJinSBDefaultURL" in repo
assert "repotweaks_seed_jinsb_default_source" in repo

# Ordinary-app packages are routed into the namespaced JInSB app engines.
assert "repotweaks_remove_app_tweaks" in repo
assert "jinsb_app_apply_in_session" in repo
assert "JinSBAppEngineManager.h" in repo
assert "repotweaks_install_app_tweak" in repo_h
assert "repotweaks_install_app_tweak" in package
assert "if (!pkg.isAppTweak) needsRunActions = YES;" in package_queue
assert "package.kind == PackageInstallKindRepoTweak && package.isAppTweak" in package_queue
assert '[INSTALLER] Requested app injection:' in detail
assert "didTapRemoveAppTweak" in detail
assert 'self.package.isAppTweak ? @"Actions"' in detail
assert 'Remove this installed app tweak' in detail
assert 'InstallProgressViewController *progress' in detail
assert '[self presentViewController:nav animated:YES completion:' in detail
assert 'settings_run_pending_actions();' in detail
assert "settings_run_pending_actions();" in detail
assert "return !failedAny;" in repo
assert "return executedAny && !failedAny;" not in repo
assert "if (ok || appTweak) repotweaks_clear_tweak_needs_apply" in repo
assert "bool ranSpringBoardTweak = false;" in repo
assert "if (!appTweak) ranSpringBoardTweak = true;" in repo
assert "if (ranSpringBoardTweak && repotweaks_running_jinsb().count) jinsb_log_in_session();" in repo
assert 'BOOL appTweak = repotweaks_string_or_empty(tweak[@"app"]).length > 0;' in repo
assert "[pending minusSet:appPending];" in repo
queue_review = (ROOT / "Cyanide/installer/QueueReviewViewController.m").read_text()
assert "if (p.isAppTweak) continue;" in queue_review
main_tab = (ROOT / "Cyanide/installer/MainTabBarController.m").read_text()
assert "settings_springboard_lost_tweaks() && settings_has_reappliable_tweaks()" not in main_tab
assert "settings_requeue_applied_tweaks_for_reapply();" in main_tab
assert main_tab.count("settings_requeue_applied_tweaks_for_reapply();") >= 2
assert "explicit Inject actions" in main_tab
assert "queue sheet is owned by the root tab controller" in main_tab
settings = (ROOT / "Cyanide/SettingsViewController.m").read_text()
assert "repotweaks_mark_all_tweaks_needs_apply();" in settings
assert "installed SpringBoard JInSB scripts reappear" in settings
assert "do not require the dropped group marker" in settings
assert "const uint64_t budgetMs = gRCDuoLocalTokenEnabled ? 45000 : 180000;" in duo_io
assert "const unsigned handshakeTimeoutMs = 8000;" in duo_io
assert 'RCIOLifecycleLog("connect_timeout budget_ms=%llu"' in duo_io
assert "kRCDuoWorkerListenerMaxRetries" in duo_io
assert "remote_call_clear_duo_session();" in duo_session
assert "gTerminusDuoGeneralActive = NO;" in duo_session
assert "Duo worker connect failed" in duo_session
assert "script_start_raw" in manager
assert "inject_app_channel" in manager
assert "#define script_start_raw ae1_script_start_raw" in engine_header

for engine in (1, 2, 3):
    header = ROOT / f"Cyanide/tweaks/JinSBAppEngine/Engine{engine}/AppEngine{engine}.h"
    text = header.read_text()
    assert f"#define RL_APP_ENGINE {engine}" in text
    assert f"#define RL_ENGINE_PREFIX ae{engine}_" in text
    assert "AppEngineSources.h.h" in text
    assert f"#define inject_bootstrap ae{engine}_inject_bootstrap" in text
    assert f"#define script_start_raw ae{engine}_script_start_raw" in text
    assert f"#define g_rl_ready ae{engine}_g_rl_ready" in text
    script_wrapper = (ROOT / f"Cyanide/tweaks/JinSBAppEngine/Engine{engine}/"
                      f"AE{engine}_Script.m").read_text()
    assert "../Shared/Prefs.m.inc" in script_wrapper
    assert "../Shared/Sources.m.inc" in script_wrapper
    rt_wrapper = (ROOT / f"Cyanide/tweaks/JinSBAppEngine/Engine{engine}/"
                  f"AE{engine}_TweakRT.m").read_text()
    assert "../Shared/AppEngineHooks.m.inc" in rt_wrapper

print("JInSB app-engine boundary ok")
