// Namespaced source/preferences symbols for one generated app engine.
// AppEngineN.h defines RL_ENGINE_PREFIX before including this file.

#define JIN_SB_APP_CAT(a, b) a##b
#define JIN_SB_APP_NAME(a, b) JIN_SB_APP_CAT(a, b)
#define JIN_SB_APP_FN(name) JIN_SB_APP_NAME(RL_ENGINE_PREFIX, name)

#define SourcesChanged JIN_SB_APP_FN(SourcesChanged)
#define kDefaultSourceURL JIN_SB_APP_FN(kDefaultSourceURL)

#define prefs_schema JIN_SB_APP_FN(prefs_schema)
#define prefs_get JIN_SB_APP_FN(prefs_get)
#define prefs_set JIN_SB_APP_FN(prefs_set)
#define prefs_reset JIN_SB_APP_FN(prefs_reset)
#define prefs_keep_copy JIN_SB_APP_FN(prefs_keep_copy)
#define rl_pref JIN_SB_APP_FN(rl_pref)
#define rl_pref_bool JIN_SB_APP_FN(rl_pref_bool)
#define rl_pref_double JIN_SB_APP_FN(rl_pref_double)
#define rl_pref_string JIN_SB_APP_FN(rl_pref_string)
#define rl_pref_choice JIN_SB_APP_FN(rl_pref_choice)
#define rl_pref_changed JIN_SB_APP_FN(rl_pref_changed)

#define sources_all JIN_SB_APP_FN(sources_all)
#define sources_add JIN_SB_APP_FN(sources_add)
#define sources_remove JIN_SB_APP_FN(sources_remove)
#define sources_refresh JIN_SB_APP_FN(sources_refresh)
#define sources_installed JIN_SB_APP_FN(sources_installed)
#define sources_installed_package JIN_SB_APP_FN(sources_installed_package)
#define sources_available_package JIN_SB_APP_FN(sources_available_package)
#define sources_install JIN_SB_APP_FN(sources_install)
#define sources_uninstall JIN_SB_APP_FN(sources_uninstall)
#define sources_compare_versions JIN_SB_APP_FN(sources_compare_versions)
#define sources_icon JIN_SB_APP_FN(sources_icon)
#define sources_prefs_schema JIN_SB_APP_FN(sources_prefs_schema)

#define tweak_script_set_active JIN_SB_APP_FN(tweak_script_set_active)
#define tweak_script_is_running JIN_SB_APP_FN(tweak_script_is_running)
