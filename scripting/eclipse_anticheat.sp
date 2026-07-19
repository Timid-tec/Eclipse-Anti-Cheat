#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdktools_trace>
#include <sdktools_hooks>
#include <sdkhooks>
#include <entity_prop_stocks>
#include <cstrike>
#include <banning>

native void SBPP_BanPlayer(int iAdmin, int iTarget, int iTime, const char[] sReason);

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int errMax)
{
	MarkNativeAsOptional("SBPP_BanPlayer");
	return APLRes_Success;
}

#define PLUGIN_VERSION "4.5.1"
#define CHAT_PREFIX "\x08[\x04Eclipse\x08]"
#define DEBUG_LEVEL_DETECTIONS 1
#define DEBUG_LEVEL_VERBOSE 2
#define DEBUG_HUD_REFRESH_INTERVAL 1.00
#define DEBUG_HUD_HOLD_TIME 3.00
#define TRIGGER_SHOT_EVENT_GRACE 0.20
#define OBS_MODE_IN_EYE 4
#define OBS_MODE_CHASE 5
#define CONFIG_NAME "eclipse"
#define CONFIG_EXEC_PATH "sourcemod/eclipse.cfg"
#define INTERP_QUERY_MASK_INTERPOLATE (1 << 0)
#define INTERP_QUERY_MASK_INTERP (1 << 1)
#define INTERP_QUERY_MASK_RATIO (1 << 2)
#define INTERP_QUERY_MASK_UPDATERATE (1 << 3)
#define INTERP_QUERY_MASK_ALL (INTERP_QUERY_MASK_INTERPOLATE | INTERP_QUERY_MASK_INTERP | INTERP_QUERY_MASK_RATIO | INTERP_QUERY_MASK_UPDATERATE)
#define CLIENT_CVAR_QUERY_COUNT 11
#define COMMAND_RATE_REFILL_GRACE 1.05
#define FORENSIC_TRACE_HISTORY 10
#define FORENSIC_ENTITY_LIMIT 2049
#define FORENSIC_BEAM_MATERIAL "materials/sprites/laserbeam.vmt"
#define EF_BONEMERGE 0x001
#define EF_NOSHADOW 0x010
#define EF_NORECEIVESHADOW 0x040
#define EF_BONEMERGE_FASTCULL 0x080
#define EF_PARENT_ANIMATES 0x200

// Eclipse's implementation is original. Public CS:GO Legacy engine and cheat
// repositories were reviewed only to validate which server-visible signals are
// meaningful; no third-party detector implementation is included here.
// Engine behavior reference: https://github.com/lua9520/source-engine-2018-cstrike15_src
// Public behavior samples: https://github.com/rollraw/qo0-csgo and
// https://github.com/Bartis1313/csgo
static const char g_ClientCvarQueryNames[CLIENT_CVAR_QUERY_COUNT][] =
{
	"sv_cheats",
	"r_drawothermodels",
	"mat_wireframe",
	"snd_show",
	"snd_visualize",
	"mat_proxy",
	"r_drawmodelstatsoverlay",
	"r_shadowwireframe",
	"r_showenvcubemap",
	"r_drawrenderboxes",
	"r_modelwireframedecal"
};

enum InterpQueryKind
{
	InterpQuery_Interpolate = 0,
	InterpQuery_Interp,
	InterpQuery_Ratio,
	InterpQuery_UpdateRate
};

public Plugin myinfo =
{
	name = "Eclipse Anti-Cheat",
	author = "Timid",
	description = "Server-side heuristic anti-cheat for CS:GO with combat surf protection and admin debug output.",
	version = PLUGIN_VERSION,
	url = ""
};

ConVar g_CvarEnable = null;
ConVar g_CvarDebug = null;
ConVar g_CvarHudX = null;
ConVar g_CvarRuleset = null;
ConVar g_CvarSurfPrefix = null;
ConVar g_CvarAutoSurfAirAccelerate = null;
ConVar g_CvarScoreDecayPerMinute = null;
ConVar g_CvarNotifyThreshold = null;
ConVar g_CvarKickThreshold = null;
ConVar g_CvarBanThreshold = null;
ConVar g_CvarRenameGotv = null;
ConVar g_CvarGotvName = null;
ConVar g_CvarForensicsEnable = null;
ConVar g_CvarForensicsMaxAngle = null;
ConVar g_CvarForensicsMaxDistance = null;
ConVar g_CvarForensicsTraceLifetime = null;
ConVar g_CvarForensicsBeamWidth = null;
ConVar g_CvarTargetTraceInterval = null;

ConVar g_CvarDetectInvalidAngles = null;
ConVar g_CvarInvalidAngleScore = null;
ConVar g_CvarMaxRoll = null;

ConVar g_CvarDetectAimSnap = null;
ConVar g_CvarAimSnapAngle = null;
ConVar g_CvarAimSnapMinDistance = null;
ConVar g_CvarAimSnapChainWindow = null;
ConVar g_CvarAimSnapChainCount = null;
ConVar g_CvarAimSnapScore = null;

ConVar g_CvarDetectSpinbot = null;
ConVar g_CvarSpinbotMinWindow = null;
ConVar g_CvarSpinbotMinYawRate = null;
ConVar g_CvarSpinbotYawPitchRatio = null;
ConVar g_CvarSpinbotChainWindow = null;
ConVar g_CvarSpinbotChainCount = null;
ConVar g_CvarSpinbotScore = null;

ConVar g_CvarDetectJitter = null;
ConVar g_CvarJitterMinYaw = null;
ConVar g_CvarJitterMaxPitch = null;
ConVar g_CvarJitterChainWindow = null;
ConVar g_CvarJitterChainCount = null;
ConVar g_CvarJitterScore = null;

ConVar g_CvarDetectAimLock = null;
ConVar g_CvarAimLockWindow = null;
ConVar g_CvarAimLockMaxError = null;
ConVar g_CvarAimLockMinDistance = null;
ConVar g_CvarAimLockMinTargetSpeed = null;
ConVar g_CvarAimLockMinTargetTravel = null;
ConVar g_CvarAimLockRecentShotWindow = null;
ConVar g_CvarAimLockChainWindow = null;
ConVar g_CvarAimLockChainCount = null;
ConVar g_CvarAimLockScore = null;

ConVar g_CvarDetectAutoShoot = null;
ConVar g_CvarAutoShootMinDistance = null;
ConVar g_CvarAutoShootMaxCmdGap = null;
ConVar g_CvarAutoShootChainWindow = null;
ConVar g_CvarAutoShootChainCount = null;
ConVar g_CvarAutoShootScore = null;

ConVar g_CvarDetectInterpExploit = null;
ConVar g_CvarInterpQueryInterval = null;
ConVar g_CvarInterpMaxValue = null;
ConVar g_CvarInterpMinRatio = null;
ConVar g_CvarInterpMaxRatio = null;
ConVar g_CvarInterpDetectNoLerp = null;
ConVar g_CvarInterpNoLerpTolerance = null;
ConVar g_CvarInterpNoLerpScore = null;
ConVar g_CvarInterpChainWindow = null;
ConVar g_CvarInterpChainCount = null;
ConVar g_CvarInterpScore = null;

ConVar g_CvarDetectTrigger = null;
ConVar g_CvarTriggerWindow = null;
ConVar g_CvarTriggerMinDistance = null;
ConVar g_CvarTriggerChainWindow = null;
ConVar g_CvarTriggerChainCount = null;
ConVar g_CvarTriggerScore = null;

ConVar g_CvarDetectBhopMacro = null;
ConVar g_CvarBhopPerfectWindow = null;
ConVar g_CvarBhopChainCount = null;
ConVar g_CvarBhopScore = null;
ConVar g_CvarBhopMaxSpeed = null;
ConVar g_CvarBhopMinAirTime = null;

ConVar g_CvarDetectFastDuck = null;
ConVar g_CvarFastDuckScore = null;
ConVar g_CvarFastDuckCooldown = null;
ConVar g_CvarFastDuckChainWindow = null;
ConVar g_CvarFastDuckChainCount = null;

ConVar g_CvarDetectUserCmdReuse = null;
ConVar g_CvarUserCmdReuseChainWindow = null;
ConVar g_CvarUserCmdReuseChainCount = null;
ConVar g_CvarUserCmdReuseScore = null;

ConVar g_CvarDetectAttackTickRewind = null;
ConVar g_CvarAttackTickRewindMinMs = null;
ConVar g_CvarAttackTickRewindChainWindow = null;
ConVar g_CvarAttackTickRewindChainCount = null;
ConVar g_CvarAttackTickRewindScore = null;
ConVar g_CvarAttackTickRewindCooldown = null;

ConVar g_CvarDetectMicroMoveAntiAim = null;
ConVar g_CvarMicroMoveWindow = null;
ConVar g_CvarMicroMoveMinSamples = null;
ConVar g_CvarMicroMoveScore = null;
ConVar g_CvarMicroMoveCooldown = null;

ConVar g_CvarDetectCommandRate = null;
ConVar g_CvarCommandRateBurstSeconds = null;
ConVar g_CvarCommandRateLatencyTolerance = null;
ConVar g_CvarCommandRateChainWindow = null;
ConVar g_CvarCommandRateChainCount = null;
ConVar g_CvarCommandRateScore = null;
ConVar g_CvarCommandRateCooldown = null;

ConVar g_CvarDetectClientCvars = null;
ConVar g_CvarClientCvarQueryInterval = null;
ConVar g_CvarClientCvarChainWindow = null;
ConVar g_CvarClientCvarChainCount = null;
ConVar g_CvarClientCvarScore = null;

ConVar g_CvarTvName = null;
ConVar g_CvarFriendlyFire = null;
ConVar g_CvarTeammatesAreEnemies = null;
ConVar g_CvarSvAirAccelerate = null;
ConVar g_CvarSvAutoBunnyHopping = null;
ConVar g_CvarSvEnableBunnyHopping = null;
ConVar g_CvarSvMinUpdateRate = null;
ConVar g_CvarSvMaxUpdateRate = null;
ConVar g_CvarSvClientMinInterpRatio = null;
ConVar g_CvarSvClientMaxInterpRatio = null;
ConVar g_CvarSvCheats = null;

bool g_CombatSurfActive = false;
float g_ServerTickInterval = 0.0;
bool g_IsSettingTvName = false;
bool g_IsExecutingPluginConfig = false;
bool g_TargetTraceNeeded = true;
bool g_PluginEnabled = true;
bool g_DetectInvalidAngles = true;
bool g_DetectAimSnap = true;
bool g_DetectSpinbot = true;
bool g_DetectJitter = true;
bool g_DetectAimLock = true;
bool g_DetectAutoShoot = true;
bool g_DetectInterpExploit = true;
bool g_DetectTrigger = true;
bool g_DetectBhopMacro = true;
bool g_DetectFastDuck = true;
bool g_DetectUserCmdReuse = true;
bool g_DetectAttackTickRewind = true;
bool g_DetectMicroMoveAntiAim = true;
bool g_DetectCommandRate = true;
bool g_DetectClientCvars = true;
bool g_ForensicsGloballyEnabled = true;
Handle g_InterpAuditTimer = null;
float g_InterpAuditTimerInterval = 0.0;
bool g_InterpAuditTimerEnabled = false;
Handle g_ClientCvarAuditTimer = null;
float g_ClientCvarAuditTimerInterval = 0.0;
bool g_ClientCvarAuditTimerEnabled = false;
float g_ClientCvarAuditResumeTime = 0.0;
Handle g_DebugHudTimer = null;
Handle g_DebugHudSyncPrimary = null;
Handle g_ForensicHudSync = null;
int g_ForensicBeamModel = 0;

float g_SuspicionScore[MAXPLAYERS + 1];
float g_LastScoreUpdate[MAXPLAYERS + 1];
float g_LastAngles[MAXPLAYERS + 1][3];
float g_LastGroundTouchTime[MAXPLAYERS + 1];
float g_LastAirStartTime[MAXPLAYERS + 1];
float g_TargetAcquireTime[MAXPLAYERS + 1];
float g_TargetAcquireDistance[MAXPLAYERS + 1];
float g_CurrentCrosshairDistance[MAXPLAYERS + 1];
float g_LastTargetTraceTime[MAXPLAYERS + 1];
float g_LastSnapEventTime[MAXPLAYERS + 1];
float g_SpinWindowStart[MAXPLAYERS + 1];
float g_SpinAccumYaw[MAXPLAYERS + 1];
float g_SpinAccumPitch[MAXPLAYERS + 1];
float g_LastSpinEventTime[MAXPLAYERS + 1];
float g_LastJitterEventTime[MAXPLAYERS + 1];
float g_LastShotTime[MAXPLAYERS + 1];
float g_AimLockWindowStart[MAXPLAYERS + 1];
float g_AimLockAccumError[MAXPLAYERS + 1];
float g_AimLockTargetTravel[MAXPLAYERS + 1];
float g_LastAimLockTargetPos[MAXPLAYERS + 1][3];
float g_LastAimLockEventTime[MAXPLAYERS + 1];
float g_LastAutoShootEventTime[MAXPLAYERS + 1];
float g_LastAttackPressTime[MAXPLAYERS + 1];
float g_LastAttackPressDistance[MAXPLAYERS + 1];
float g_LastInterpEventTime[MAXPLAYERS + 1];
float g_ClientInterpValue[MAXPLAYERS + 1];
float g_ClientInterpRatioValue[MAXPLAYERS + 1];
float g_ClientUpdateRateValue[MAXPLAYERS + 1];
float g_LastInterpAuditRequestTime[MAXPLAYERS + 1];
float g_LastTriggerEventTime[MAXPLAYERS + 1];
float g_LastInvalidAnglesTime[MAXPLAYERS + 1];
float g_LastFastDuckTime[MAXPLAYERS + 1];
float g_LastFastDuckSampleTime[MAXPLAYERS + 1];
float g_LastUserCmdReuseTime[MAXPLAYERS + 1];
float g_LastUserCmdSampleTime[MAXPLAYERS + 1];
float g_LastRunCmdTime[MAXPLAYERS + 1];
float g_LastAttackTickRewindTime[MAXPLAYERS + 1];
float g_LastAttackTickRewindDetectionTime[MAXPLAYERS + 1];
float g_MicroMoveWindowStart[MAXPLAYERS + 1];
float g_LastMicroMoveSampleTime[MAXPLAYERS + 1];
float g_LastMicroMoveDetectionTime[MAXPLAYERS + 1];
float g_CommandRateBudget[MAXPLAYERS + 1];
float g_CommandRateBudgetTime[MAXPLAYERS + 1];
float g_LastCommandRateLatency[MAXPLAYERS + 1];
float g_LastCommandRateEventTime[MAXPLAYERS + 1];
float g_LastCommandRateDetectionTime[MAXPLAYERS + 1];
float g_LastClientCvarInvalidTime[MAXPLAYERS + 1];
float g_LastAdminNoticeTime[MAXPLAYERS + 1];
float g_ForensicTraceStart[MAXPLAYERS + 1][FORENSIC_TRACE_HISTORY][3];
float g_ForensicTraceEnd[MAXPLAYERS + 1][FORENSIC_TRACE_HISTORY][3];
float g_ForensicTraceTime[MAXPLAYERS + 1][FORENSIC_TRACE_HISTORY];
float g_LastForensicHurtTime[MAXPLAYERS + 1];

int g_LastButtons[MAXPLAYERS + 1];
int g_CurrentCrosshairTarget[MAXPLAYERS + 1];
int g_TargetAcquireCmd[MAXPLAYERS + 1];
int g_SnapChain[MAXPLAYERS + 1];
int g_SpinChain[MAXPLAYERS + 1];
int g_SpinSampleCount[MAXPLAYERS + 1];
int g_JitterChain[MAXPLAYERS + 1];
int g_LastYawDirection[MAXPLAYERS + 1];
int g_AimLockChain[MAXPLAYERS + 1];
int g_AimLockTrackedTarget[MAXPLAYERS + 1];
int g_AimLockSampleCount[MAXPLAYERS + 1];
int g_LastAttackPressCmd[MAXPLAYERS + 1];
int g_LastAttackPressTarget[MAXPLAYERS + 1];
int g_AutoShootChain[MAXPLAYERS + 1];
int g_InterpChain[MAXPLAYERS + 1];
int g_InterpQueryMask[MAXPLAYERS + 1];
int g_TriggerChain[MAXPLAYERS + 1];
int g_BhopPerfectStreak[MAXPLAYERS + 1];
int g_FastDuckChain[MAXPLAYERS + 1];
int g_HighestUserCmdNumber[MAXPLAYERS + 1];
int g_UserCmdReuseChain[MAXPLAYERS + 1];
int g_LastRunCmdNumber[MAXPLAYERS + 1];
int g_LastRunCmdTickCount[MAXPLAYERS + 1];
int g_AttackTickRewindChain[MAXPLAYERS + 1];
int g_MicroMoveSamples[MAXPLAYERS + 1];
int g_LastMicroMoveDirection[MAXPLAYERS + 1];
int g_CommandRateChain[MAXPLAYERS + 1];
int g_ClientCvarQueryIndex[MAXPLAYERS + 1];
int g_ClientCvarQueryOrder[MAXPLAYERS + 1][CLIENT_CVAR_QUERY_COUNT];
int g_ClientCvarInvalidChain[MAXPLAYERS + 1];
int g_ForensicTraceNext[MAXPLAYERS + 1];
int g_ForensicTraceVictim[MAXPLAYERS + 1][FORENSIC_TRACE_HISTORY];
int g_ForensicTraceHitgroup[MAXPLAYERS + 1][FORENSIC_TRACE_HISTORY];
int g_ForensicTraceDamage[MAXPLAYERS + 1][FORENSIC_TRACE_HISTORY];
int g_LastForensicHurtVictim[MAXPLAYERS + 1];
int g_LastForensicHurtHitgroup[MAXPLAYERS + 1];
int g_LastForensicHurtDamage[MAXPLAYERS + 1];
int g_ForensicGlowEntityRef[MAXPLAYERS + 1];
int g_ForensicGlowSuspectUserId[MAXPLAYERS + 1];
int g_ForensicGlowTargetUserId[MAXPLAYERS + 1];
int g_ForensicGlowOwnerUserId[FORENSIC_ENTITY_LIMIT];

bool g_HasLastAngles[MAXPLAYERS + 1];
bool g_WasOnGround[MAXPLAYERS + 1];
bool g_ActionTaken[MAXPLAYERS + 1];
bool g_PendingAutoShoot[MAXPLAYERS + 1];
bool g_TargetAcquireReliable[MAXPLAYERS + 1];
bool g_ClientInterpolateEnabled[MAXPLAYERS + 1];
bool g_ForensicTraceHit[MAXPLAYERS + 1][FORENSIC_TRACE_HISTORY];
bool g_ForensicsEnabled[MAXPLAYERS + 1];
bool g_ForensicHudVisible[MAXPLAYERS + 1];

char g_LastDetector[MAXPLAYERS + 1][32];
char g_LastDetectionDetail[MAXPLAYERS + 1][192];
float g_LastDetectionTime[MAXPLAYERS + 1];
int g_DetectionCount[MAXPLAYERS + 1];

int g_DebugWatchUserId[MAXPLAYERS + 1];
int g_DebugSelectedUserId[MAXPLAYERS + 1];
bool g_SpectatorHudEnabled[MAXPLAYERS + 1];
bool g_SpectatorHudVisible[MAXPLAYERS + 1];

public void OnPluginStart()
{
	g_ServerTickInterval = GetTickInterval();
	g_CvarEnable = CreateConVar("sm_eclipse_enable", "1", "Enable or disable Eclipse.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarDebug = CreateConVar("sm_eclipse_debug", "0", "Debug output level. 0=off, 1=server detections, 2=server detections plus admin chat.", FCVAR_NONE, true, 0.0, true, 2.0);
	g_CvarHudX = CreateConVar("sm_eclipse_hud_x", "0.018", "Horizontal start position of the spectator HUD. 0.018 places the compact HUD on the left.", FCVAR_NONE, true, 0.0, true, 0.75);
	g_CvarRuleset = CreateConVar("sm_eclipse_ruleset", "auto", "Movement ruleset: auto, normal, or combat_surf.", FCVAR_NONE);
	g_CvarSurfPrefix = CreateConVar("sm_eclipse_surf_prefix", "surf_", "Map-name prefix that auto-enables combat surf protections when ruleset is auto.", FCVAR_NONE);
	g_CvarAutoSurfAirAccelerate = CreateConVar("sm_eclipse_auto_surf_airaccelerate", "100.0", "If sv_airaccelerate is at or above this value and ruleset is auto, treat the server as combat surf.", FCVAR_NONE, true, 1.0, true, 5000.0);
	g_CvarScoreDecayPerMinute = CreateConVar("sm_eclipse_score_decay_per_minute", "8.0", "Suspicion score removed each minute while a player stays clean.", FCVAR_NONE, true, 0.0, true, 500.0);
	g_CvarNotifyThreshold = CreateConVar("sm_eclipse_notify_threshold", "40.0", "Suspicion score required before admins are notified.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarKickThreshold = CreateConVar("sm_eclipse_kick_threshold", "0.0", "Suspicion score required before Eclipse kicks a player. 0 disables kicking.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarBanThreshold = CreateConVar("sm_eclipse_ban_threshold", "0.0", "Suspicion score required before Eclipse permanently bans a player. 0 disables banning.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarRenameGotv = CreateConVar("sm_eclipse_rename_gotv", "1", "Rename CS:GO GOTV to the configured Eclipse TV name.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarGotvName = CreateConVar("sm_eclipse_gotv_name", "eclipse-tv", "Display name enforced on the tv_name cvar when GOTV renaming is enabled.", FCVAR_NONE);
	g_CvarForensicsEnable = CreateConVar("sm_eclipse_forensics_enable", "1", "Enable authorized spectator-only forensic overlays.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarForensicsMaxAngle = CreateConVar("sm_eclipse_forensics_max_angle", "25.0", "Maximum aim error in degrees for the nearest forensic target outline.", FCVAR_NONE, true, 1.0, true, 90.0);
	g_CvarForensicsMaxDistance = CreateConVar("sm_eclipse_forensics_max_distance", "6000.0", "Maximum distance for forensic target outlines and aim rays.", FCVAR_NONE, true, 100.0, true, 20000.0);
	g_CvarForensicsTraceLifetime = CreateConVar("sm_eclipse_forensics_trace_lifetime", "1.50", "Seconds recent bullet traces remain in an authorized spectator's overlay.", FCVAR_NONE, true, 0.5, true, 5.0);
	g_CvarForensicsBeamWidth = CreateConVar("sm_eclipse_forensics_beam_width", "0.80", "Width of client-only forensic beams.", FCVAR_NONE, true, 0.1, true, 5.0);
	g_CvarTargetTraceInterval = CreateConVar("sm_eclipse_target_trace_interval", "0.020", "Seconds between routine hostile crosshair traces. New attack presses and large aim changes are always traced immediately.", FCVAR_NONE, true, 0.0, true, 0.1);

	g_CvarDetectInvalidAngles = CreateConVar("sm_eclipse_detect_invalid_angles", "1", "Detect impossible pitch/roll values often used by anti-aim cheats.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarInvalidAngleScore = CreateConVar("sm_eclipse_invalid_angle_score", "45.0", "Score added for an impossible eye-angle packet.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarMaxRoll = CreateConVar("sm_eclipse_max_roll", "10.0", "Maximum allowed absolute roll angle before a packet is treated as invalid.", FCVAR_NONE, true, 0.0, true, 180.0);

	g_CvarDetectAimSnap = CreateConVar("sm_eclipse_detect_aimsnap", "1", "Detect repeated large aim snaps directly onto hostile players.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarAimSnapAngle = CreateConVar("sm_eclipse_aimsnap_angle", "38.0", "Minimum single-command angle change required to count as a suspicious aim snap.", FCVAR_NONE, true, 1.0, true, 180.0);
	g_CvarAimSnapMinDistance = CreateConVar("sm_eclipse_aimsnap_min_distance", "450.0", "Minimum eye-to-target distance required for aim snap detection.", FCVAR_NONE, true, 0.0, true, 10000.0);
	g_CvarAimSnapChainWindow = CreateConVar("sm_eclipse_aimsnap_chain_window", "10.0", "Seconds allowed between suspicious aim snap events before the chain resets.", FCVAR_NONE, true, 0.1, true, 60.0);
	g_CvarAimSnapChainCount = CreateConVar("sm_eclipse_aimsnap_chain_count", "3", "Repeated aim snap events required before score is added.", FCVAR_NONE, true, 1.0, true, 20.0);
	g_CvarAimSnapScore = CreateConVar("sm_eclipse_aimsnap_score", "22.0", "Score added when a repeated aim snap chain is completed.", FCVAR_NONE, true, 0.0, true, 1000.0);

	g_CvarDetectSpinbot = CreateConVar("sm_eclipse_detect_spinbot", "1", "Detect sustained, yaw-dominant spinning that matches common spin-bot behaviour.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarSpinbotMinWindow = CreateConVar("sm_eclipse_spinbot_min_window", "0.80", "Seconds of continuous angle samples required before Eclipse evaluates spin-bot behaviour.", FCVAR_NONE, true, 0.1, true, 10.0);
	g_CvarSpinbotMinYawRate = CreateConVar("sm_eclipse_spinbot_min_yaw_rate", "1200.0", "Minimum average yaw rotation speed in degrees per second required for a suspicious spin-bot window.", FCVAR_NONE, true, 90.0, true, 10000.0);
	g_CvarSpinbotYawPitchRatio = CreateConVar("sm_eclipse_spinbot_yaw_pitch_ratio", "3.0", "Minimum yaw-to-pitch movement ratio required before a spin window is treated as suspicious.", FCVAR_NONE, true, 1.0, true, 50.0);
	g_CvarSpinbotChainWindow = CreateConVar("sm_eclipse_spinbot_chain_window", "5.0", "Seconds allowed between suspicious spin windows before the chain resets.", FCVAR_NONE, true, 0.1, true, 60.0);
	g_CvarSpinbotChainCount = CreateConVar("sm_eclipse_spinbot_chain_count", "2", "Suspicious spin windows required before score is added.", FCVAR_NONE, true, 1.0, true, 20.0);
	g_CvarSpinbotScore = CreateConVar("sm_eclipse_spinbot_score", "30.0", "Score added when a repeated spin-bot chain is completed.", FCVAR_NONE, true, 0.0, true, 1000.0);

	g_CvarDetectJitter = CreateConVar("sm_eclipse_detect_jitter", "1", "Detect anti-aim style yaw jitter that rapidly alternates direction without active shooting.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarJitterMinYaw = CreateConVar("sm_eclipse_jitter_min_yaw", "70.0", "Minimum yaw change per command required before a jitter anti-aim sample is counted.", FCVAR_NONE, true, 10.0, true, 180.0);
	g_CvarJitterMaxPitch = CreateConVar("sm_eclipse_jitter_max_pitch", "12.0", "Maximum pitch change per command allowed while counting jitter anti-aim samples.", FCVAR_NONE, true, 0.0, true, 90.0);
	g_CvarJitterChainWindow = CreateConVar("sm_eclipse_jitter_chain_window", "4.0", "Seconds allowed between jitter anti-aim samples before the chain resets.", FCVAR_NONE, true, 0.1, true, 60.0);
	g_CvarJitterChainCount = CreateConVar("sm_eclipse_jitter_chain_count", "4", "Alternating jitter anti-aim samples required before score is added.", FCVAR_NONE, true, 1.0, true, 30.0);
	g_CvarJitterScore = CreateConVar("sm_eclipse_jitter_score", "26.0", "Score added when a repeated jitter anti-aim chain is completed.", FCVAR_NONE, true, 0.0, true, 1000.0);

	g_CvarDetectAimLock = CreateConVar("sm_eclipse_detect_aimlock", "1", "Detect repeated low-error tracking of moving hostile players while firing.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarAimLockWindow = CreateConVar("sm_eclipse_aimlock_window", "0.70", "Seconds of continuous target tracking required before Eclipse evaluates aimlock behaviour.", FCVAR_NONE, true, 0.1, true, 10.0);
	g_CvarAimLockMaxError = CreateConVar("sm_eclipse_aimlock_max_error", "1.35", "Maximum average angular error to a moving hostile target allowed for an aimlock window.", FCVAR_NONE, true, 0.1, true, 30.0);
	g_CvarAimLockMinDistance = CreateConVar("sm_eclipse_aimlock_min_distance", "450.0", "Minimum eye-to-target distance required for aimlock detection.", FCVAR_NONE, true, 0.0, true, 10000.0);
	g_CvarAimLockMinTargetSpeed = CreateConVar("sm_eclipse_aimlock_min_target_speed", "140.0", "Minimum horizontal target speed required before a tracking window is treated as suspicious.", FCVAR_NONE, true, 1.0, true, 5000.0);
	g_CvarAimLockMinTargetTravel = CreateConVar("sm_eclipse_aimlock_min_target_travel", "110.0", "Minimum target travel during the tracking window required for aimlock suspicion.", FCVAR_NONE, true, 1.0, true, 10000.0);
	g_CvarAimLockRecentShotWindow = CreateConVar("sm_eclipse_aimlock_recent_shot_window", "0.35", "Seconds after a shot during which Eclipse continues evaluating aimlock tracking.", FCVAR_NONE, true, 0.05, true, 5.0);
	g_CvarAimLockChainWindow = CreateConVar("sm_eclipse_aimlock_chain_window", "8.0", "Seconds allowed between suspicious aimlock windows before the chain resets.", FCVAR_NONE, true, 0.1, true, 60.0);
	g_CvarAimLockChainCount = CreateConVar("sm_eclipse_aimlock_chain_count", "3", "Suspicious aimlock windows required before score is added.", FCVAR_NONE, true, 1.0, true, 20.0);
	g_CvarAimLockScore = CreateConVar("sm_eclipse_aimlock_score", "18.0", "Score added when a repeated aimlock chain is completed.", FCVAR_NONE, true, 0.0, true, 1000.0);

	g_CvarDetectAutoShoot = CreateConVar("sm_eclipse_detect_autoshoot", "1", "Detect repeated one-tick autoshoot style shots right as a hostile target is acquired.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarAutoShootMinDistance = CreateConVar("sm_eclipse_autoshoot_min_distance", "350.0", "Minimum eye-to-target distance required for autoshoot detection.", FCVAR_NONE, true, 0.0, true, 10000.0);
	g_CvarAutoShootMaxCmdGap = CreateConVar("sm_eclipse_autoshoot_max_cmd_gap", "1", "Maximum command gap between target acquisition and attack press for an autoshoot sample.", FCVAR_NONE, true, 0.0, true, 8.0);
	g_CvarAutoShootChainWindow = CreateConVar("sm_eclipse_autoshoot_chain_window", "10.0", "Seconds allowed between suspicious autoshoot samples before the chain resets.", FCVAR_NONE, true, 0.1, true, 60.0);
	g_CvarAutoShootChainCount = CreateConVar("sm_eclipse_autoshoot_chain_count", "3", "Suspicious autoshoot samples required before score is added.", FCVAR_NONE, true, 1.0, true, 20.0);
	g_CvarAutoShootScore = CreateConVar("sm_eclipse_autoshoot_score", "20.0", "Score added when a repeated autoshoot chain is completed.", FCVAR_NONE, true, 0.0, true, 1000.0);

	g_CvarDetectInterpExploit = CreateConVar("sm_eclipse_detect_interp_exploit", "0", "Query client interp settings and flag repeated backtrack-style interpolation abuse. Off by default for CS:GO Legacy false-positive reduction.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarInterpQueryInterval = CreateConVar("sm_eclipse_interp_query_interval", "45.0", "Seconds between client interp audits.", FCVAR_NONE, true, 5.0, true, 600.0);
	g_CvarInterpMaxValue = CreateConVar("sm_eclipse_interp_max_value", "0.045", "Maximum effective interpolation value allowed before an interp audit is treated as suspicious.", FCVAR_NONE, true, 0.001, true, 1.0);
	g_CvarInterpMinRatio = CreateConVar("sm_eclipse_interp_min_ratio", "1.0", "Minimum allowed cl_interp_ratio before an interp audit is treated as suspicious.", FCVAR_NONE, true, 0.0, true, 32.0);
	g_CvarInterpMaxRatio = CreateConVar("sm_eclipse_interp_max_ratio", "2.0", "Maximum allowed cl_interp_ratio before an interp audit is treated as suspicious.", FCVAR_NONE, true, 0.0, true, 32.0);
	g_CvarInterpDetectNoLerp = CreateConVar("sm_eclipse_interp_detect_nolerp", "1", "Detect engine lerp below the conservative minimum allowed by this server.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarInterpNoLerpTolerance = CreateConVar("sm_eclipse_interp_nolerp_tolerance", "0.95", "Tolerance applied to the server-derived minimum lerp before a no-lerp sample is suspicious.", FCVAR_NONE, true, 0.5, true, 1.0);
	g_CvarInterpNoLerpScore = CreateConVar("sm_eclipse_interp_nolerp_score", "50.0", "Score added when an interp chain completes on a no-lerp sample.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarInterpChainWindow = CreateConVar("sm_eclipse_interp_chain_window", "180.0", "Seconds allowed between suspicious interp audits before the chain resets.", FCVAR_NONE, true, 1.0, true, 3600.0);
	g_CvarInterpChainCount = CreateConVar("sm_eclipse_interp_chain_count", "2", "Suspicious interp audits required before score is added.", FCVAR_NONE, true, 1.0, true, 20.0);
	g_CvarInterpScore = CreateConVar("sm_eclipse_interp_score", "16.0", "Score added when a repeated interp exploit chain is completed.", FCVAR_NONE, true, 0.0, true, 1000.0);

	g_CvarDetectTrigger = CreateConVar("sm_eclipse_detect_trigger", "1", "Detect repeated shots that happen within an inhumanly small time after a target enters the crosshair.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarTriggerWindow = CreateConVar("sm_eclipse_trigger_window", "0.030", "Maximum time after target acquisition for triggerbot suspicion.", FCVAR_NONE, true, 0.001, true, 1.0);
	g_CvarTriggerMinDistance = CreateConVar("sm_eclipse_trigger_min_distance", "350.0", "Minimum eye-to-target distance required for trigger detection.", FCVAR_NONE, true, 0.0, true, 10000.0);
	g_CvarTriggerChainWindow = CreateConVar("sm_eclipse_trigger_chain_window", "12.0", "Seconds allowed between suspicious trigger events before the chain resets.", FCVAR_NONE, true, 0.1, true, 60.0);
	g_CvarTriggerChainCount = CreateConVar("sm_eclipse_trigger_chain_count", "4", "Repeated suspicious trigger events required before score is added.", FCVAR_NONE, true, 1.0, true, 20.0);
	g_CvarTriggerScore = CreateConVar("sm_eclipse_trigger_score", "18.0", "Score added when a repeated trigger chain is completed.", FCVAR_NONE, true, 0.0, true, 1000.0);

	g_CvarDetectBhopMacro = CreateConVar("sm_eclipse_detect_bhop_macro", "1", "Detect repeated perfect jump timings when the server is not in combat surf or auto-bhop mode.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarBhopPerfectWindow = CreateConVar("sm_eclipse_bhop_perfect_window", "0.010", "Maximum landing-to-jump timing to count as a perfect bhop.", FCVAR_NONE, true, 0.001, true, 0.1);
	g_CvarBhopChainCount = CreateConVar("sm_eclipse_bhop_chain_count", "12", "Perfect bhops in a row required before score is added.", FCVAR_NONE, true, 2.0, true, 64.0);
	g_CvarBhopScore = CreateConVar("sm_eclipse_bhop_score", "20.0", "Score added when the perfect bhop chain threshold is reached.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarBhopMaxSpeed = CreateConVar("sm_eclipse_bhop_max_speed", "380.0", "Maximum horizontal speed allowed for bhop-macro checking. Higher custom-speed modes are ignored to reduce false positives.", FCVAR_NONE, true, 0.0, true, 5000.0);
	g_CvarBhopMinAirTime = CreateConVar("sm_eclipse_bhop_min_air_time", "0.25", "Minimum airborne time required before a landing can continue a bhop streak.", FCVAR_NONE, true, 0.0, true, 5.0);

	g_CvarDetectFastDuck = CreateConVar("sm_eclipse_detect_fastduck", "1", "Detect the impossible CS:GO user-command flag used by anti-duck-delay cheats.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarFastDuckScore = CreateConVar("sm_eclipse_fastduck_score", "65.0", "Score added for an impossible fast-duck command flag.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarFastDuckCooldown = CreateConVar("sm_eclipse_fastduck_cooldown", "15.0", "Minimum seconds between scored fast-duck packets from the same player.", FCVAR_NONE, true, 1.0, true, 300.0);
	g_CvarFastDuckChainWindow = CreateConVar("sm_eclipse_fastduck_chain_window", "1.0", "Seconds allowed between fast-duck command samples before the chain resets.", FCVAR_NONE, true, 0.1, true, 10.0);
	g_CvarFastDuckChainCount = CreateConVar("sm_eclipse_fastduck_chain_count", "3", "Repeated fast-duck command samples required before score is added.", FCVAR_NONE, true, 2.0, true, 20.0);

	g_CvarDetectUserCmdReuse = CreateConVar("sm_eclipse_detect_usercmd_reuse", "0", "Detect repeated backward reuse of old CS:GO user-command numbers. Off by default for CS:GO Legacy false-positive reduction.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarUserCmdReuseChainWindow = CreateConVar("sm_eclipse_usercmd_reuse_chain_window", "10.0", "Seconds allowed between backward user-command samples before the chain resets.", FCVAR_NONE, true, 0.1, true, 60.0);
	g_CvarUserCmdReuseChainCount = CreateConVar("sm_eclipse_usercmd_reuse_chain_count", "2", "Backward user-command samples required before score is added.", FCVAR_NONE, true, 2.0, true, 20.0);
	g_CvarUserCmdReuseScore = CreateConVar("sm_eclipse_usercmd_reuse_score", "60.0", "Score added when a repeated old user-command chain completes.", FCVAR_NONE, true, 0.0, true, 1000.0);

	g_CvarDetectAttackTickRewind = CreateConVar("sm_eclipse_detect_attack_tick_rewind", "1", "Detect repeated attack commands that rewind tick_count relative to the immediately preceding command.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarAttackTickRewindMinMs = CreateConVar("sm_eclipse_attack_tick_rewind_min_ms", "70.0", "Minimum backward tick_count jump in milliseconds required for an attack-rewind sample.", FCVAR_NONE, true, 20.0, true, 500.0);
	g_CvarAttackTickRewindChainWindow = CreateConVar("sm_eclipse_attack_tick_rewind_chain_window", "20.0", "Seconds allowed between suspicious attack tick rewinds before the chain resets.", FCVAR_NONE, true, 1.0, true, 120.0);
	g_CvarAttackTickRewindChainCount = CreateConVar("sm_eclipse_attack_tick_rewind_chain_count", "3", "Repeated attack tick rewinds required before score is added.", FCVAR_NONE, true, 2.0, true, 20.0);
	g_CvarAttackTickRewindScore = CreateConVar("sm_eclipse_attack_tick_rewind_score", "30.0", "Score added when an attack tick-rewind chain completes.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarAttackTickRewindCooldown = CreateConVar("sm_eclipse_attack_tick_rewind_cooldown", "30.0", "Minimum seconds between scored attack tick-rewind chains from the same player.", FCVAR_NONE, true, 1.0, true, 300.0);

	g_CvarDetectMicroMoveAntiAim = CreateConVar("sm_eclipse_detect_micromove_aa", "1", "Detect the repeated tiny alternating forward-move pattern used by common CS:GO Legacy desync anti-aim code.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarMicroMoveWindow = CreateConVar("sm_eclipse_micromove_window", "0.75", "Minimum uninterrupted anti-aim micro-movement window before scoring.", FCVAR_NONE, true, 0.25, true, 3.0);
	g_CvarMicroMoveMinSamples = CreateConVar("sm_eclipse_micromove_min_samples", "32", "Minimum alternating micro-movement samples required inside the detection window.", FCVAR_NONE, true, 12.0, true, 256.0);
	g_CvarMicroMoveScore = CreateConVar("sm_eclipse_micromove_score", "30.0", "Score added for a completed anti-aim micro-movement window.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarMicroMoveCooldown = CreateConVar("sm_eclipse_micromove_cooldown", "30.0", "Minimum seconds between scored anti-aim micro-movement windows from the same player.", FCVAR_NONE, true, 1.0, true, 300.0);

	g_CvarDetectCommandRate = CreateConVar("sm_eclipse_detect_command_rate", "0", "Detect sustained user-command throughput above the server tick rate without using player velocity. Off by default for CS:GO Legacy false-positive reduction.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarCommandRateBurstSeconds = CreateConVar("sm_eclipse_command_rate_burst_seconds", "2.0", "Seconds of server-tick command credit retained to absorb choke and normal packet bursts.", FCVAR_NONE, true, 0.5, true, 5.0);
	g_CvarCommandRateLatencyTolerance = CreateConVar("sm_eclipse_command_rate_latency_tolerance", "0.010", "Outgoing latency change that resets command-rate evidence as a lag burst.", FCVAR_NONE, true, 0.0, true, 0.2);
	g_CvarCommandRateChainWindow = CreateConVar("sm_eclipse_command_rate_chain_window", "3.0", "Seconds allowed between exhausted command-credit samples before the chain resets.", FCVAR_NONE, true, 0.1, true, 30.0);
	g_CvarCommandRateChainCount = CreateConVar("sm_eclipse_command_rate_chain_count", "30", "Stable-latency command-credit exhaustion samples required before score is added.", FCVAR_NONE, true, 5.0, true, 500.0);
	g_CvarCommandRateScore = CreateConVar("sm_eclipse_command_rate_score", "45.0", "Score added for sustained impossible command throughput.", FCVAR_NONE, true, 0.0, true, 1000.0);
	g_CvarCommandRateCooldown = CreateConVar("sm_eclipse_command_rate_cooldown", "30.0", "Minimum seconds between scored command-rate chains from the same player.", FCVAR_NONE, true, 1.0, true, 300.0);

	g_CvarDetectClientCvars = CreateConVar("sm_eclipse_detect_client_cvars", "0", "Audit cheat-protected client rendering and sound ConVars. Off by default for CS:GO Legacy false-positive reduction.", FCVAR_NONE, true, 0.0, true, 1.0);
	g_CvarClientCvarQueryInterval = CreateConVar("sm_eclipse_client_cvar_query_interval", "10.0", "Seconds between each rotating client ConVar query.", FCVAR_NONE, true, 5.0, true, 300.0);
	g_CvarClientCvarChainWindow = CreateConVar("sm_eclipse_client_cvar_chain_window", "180.0", "Seconds allowed between invalid client ConVar responses before the chain resets.", FCVAR_NONE, true, 10.0, true, 3600.0);
	g_CvarClientCvarChainCount = CreateConVar("sm_eclipse_client_cvar_chain_count", "2", "Invalid client ConVar responses required before score is added.", FCVAR_NONE, true, 1.0, true, 10.0);
	g_CvarClientCvarScore = CreateConVar("sm_eclipse_client_cvar_score", "75.0", "Score added when the invalid client ConVar chain completes.", FCVAR_NONE, true, 0.0, true, 1000.0);

	HookEvent("player_spawn", Event_PlayerSpawn, EventHookMode_Post);
	HookEvent("player_death", Event_PlayerDeath, EventHookMode_Post);
	HookEvent("weapon_fire", Event_WeaponFire, EventHookMode_Post);
	HookEvent("bullet_impact", Event_BulletImpact, EventHookMode_Post);
	HookEvent("player_hurt", Event_PlayerHurt, EventHookMode_Post);

	RegAdminCmd("sm_eclipse_status", Command_Status, ADMFLAG_GENERIC, "Show Eclipse status for yourself or a target.");
	RegAdminCmd("sm_eclipse_reset", Command_Reset, ADMFLAG_ROOT, "Reset Eclipse score and transient state for a target.");
	RegAdminCmd("sm_eclipse_test", Command_TestDetection, ADMFLAG_ROOT, "Create a harmless Eclipse self-test detection without kicking or banning.");
	RegAdminCmd("sm_eclipse_reloadcfg", Command_ReloadCfg, ADMFLAG_ROOT, "Reload Eclipse cvars from cfg/sourcemod/eclipse.cfg.");
	RegAdminCmd("sm_eclipse", Command_DebugMenu, ADMFLAG_GENERIC, "Open the Eclipse admin debug menu.");
	RegAdminCmd("sm_eclipse_menu", Command_DebugMenu, ADMFLAG_GENERIC, "Open the Eclipse admin debug menu.");
	RegAdminCmd("sm_eclipse_spechud", Command_SpectatorHud, ADMFLAG_GENERIC, "Toggle the Eclipse spectator debug HUD for yourself.");
	RegAdminCmd("sm_eclipse_forensics", Command_Forensics, ADMFLAG_BAN, "Toggle authorized spectator-only outlines, hitbox guides, and bullet traces.");

	HookCoreConVars();
	HookSettingsConVars();

	AutoExecConfig(true, CONFIG_NAME);

	g_DebugHudSyncPrimary = CreateHudSynchronizer();
	g_ForensicHudSync = CreateHudSynchronizer();
	RefreshSettings();

	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			ResetClientState(client, true);
			g_SpectatorHudEnabled[client] = true;
			g_ForensicsEnabled[client] = false;
		}
	}
}

public void OnConfigsExecuted()
{
	ExecutePluginConfig();
	RefreshSettings();
}

public void OnMapStart()
{
	g_ServerTickInterval = GetTickInterval();
	g_ForensicBeamModel = PrecacheModel(FORENSIC_BEAM_MATERIAL, true);
	RefreshSettings();
	ResetAllClients(true);
}

public void OnMapEnd()
{
	RemoveAllForensicGlows();
	StopDebugHudTimer();
	StopInterpAuditTimer();
	StopClientCvarAuditTimer();
}

public void OnPluginEnd()
{
	RemoveAllForensicGlows();
	StopDebugHudTimer();
	StopInterpAuditTimer();
	StopClientCvarAuditTimer();

	if (g_DebugHudSyncPrimary != null)
	{
		delete g_DebugHudSyncPrimary;
		g_DebugHudSyncPrimary = null;
	}
	if (g_ForensicHudSync != null)
	{
		delete g_ForensicHudSync;
		g_ForensicHudSync = null;
	}
}

void StopDebugHudTimer()
{
	if (g_DebugHudTimer != null)
	{
		delete g_DebugHudTimer;
		g_DebugHudTimer = null;
	}
}

void RefreshDebugHudTimer()
{
	bool shouldRun = g_PluginEnabled && g_CvarDebug.IntValue > 0;
	if (!shouldRun)
	{
		bool wasRunning = g_DebugHudTimer != null;
		StopDebugHudTimer();
		if (!wasRunning)
		{
			return;
		}
		for (int client = 1; client <= MaxClients; client++)
		{
			if (IsClientInGame(client))
			{
				ClearSpectatorDebugHud(client);
				ClearForensicOverlay(client);
			}
		}
		return;
	}

	if (g_DebugHudTimer == null)
	{
		g_DebugHudTimer = CreateTimer(DEBUG_HUD_REFRESH_INTERVAL, Timer_DebugSpectatorHud, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	}
}

void StopInterpAuditTimer()
{
	if (g_InterpAuditTimer != null)
	{
		delete g_InterpAuditTimer;
		g_InterpAuditTimer = null;
	}

	g_InterpAuditTimerEnabled = false;
	g_InterpAuditTimerInterval = 0.0;
}

void StopClientCvarAuditTimer()
{
	if (g_ClientCvarAuditTimer != null)
	{
		delete g_ClientCvarAuditTimer;
		g_ClientCvarAuditTimer = null;
	}

	g_ClientCvarAuditTimerEnabled = false;
	g_ClientCvarAuditTimerInterval = 0.0;
}

public void OnClientPutInServer(int client)
{
	ResetClientState(client, true);
	g_DebugWatchUserId[client] = 0;
	g_DebugSelectedUserId[client] = 0;
	g_SpectatorHudEnabled[client] = true;
	g_SpectatorHudVisible[client] = false;
	g_ForensicsEnabled[client] = false;
	g_ForensicHudVisible[client] = false;

	if (IsTrackedPlayer(client))
	{
		CreateTimer(15.0, Timer_InterpAuditClient, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
	}
}

public void OnClientDisconnect(int client)
{
	int userId = GetClientUserId(client);
	RemoveForensicGlow(client);
	for (int admin = 1; admin <= MaxClients; admin++)
	{
		if (g_ForensicGlowSuspectUserId[admin] == userId || g_ForensicGlowTargetUserId[admin] == userId)
		{
			RemoveForensicGlow(admin);
		}

		if (g_DebugWatchUserId[admin] != userId)
		{
			continue;
		}

		g_DebugWatchUserId[admin] = 0;
		if (admin != client && IsClientInGame(admin))
		{
			PrintToChat(admin, "%s Your watched player disconnected; live watch is now off.", CHAT_PREFIX);
		}
	}

	ResetClientState(client, true);
	g_DebugWatchUserId[client] = 0;
	g_DebugSelectedUserId[client] = 0;
	g_SpectatorHudEnabled[client] = true;
	g_SpectatorHudVisible[client] = false;
	g_ForensicsEnabled[client] = false;
	g_ForensicHudVisible[client] = false;
}

public void OnEntityDestroyed(int entity)
{
	if (entity <= MaxClients || entity >= FORENSIC_ENTITY_LIMIT)
	{
		return;
	}

	int ownerUserId = g_ForensicGlowOwnerUserId[entity];
	g_ForensicGlowOwnerUserId[entity] = 0;
	int owner = GetClientOfUserId(ownerUserId);
	if (owner > 0)
	{
		g_ForensicGlowEntityRef[owner] = 0;
		g_ForensicGlowSuspectUserId[owner] = 0;
		g_ForensicGlowTargetUserId[owner] = 0;
	}
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (!IsTrackedPlayer(client))
	{
		return;
	}

	ResetClientTransientState(client);
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (!IsValidClient(client))
	{
		return;
	}

	ResetClientTransientState(client);
}

public void Event_WeaponFire(Event event, const char[] name, bool dontBroadcast)
{
	if (!g_PluginEnabled)
	{
		return;
	}

	int client = GetClientOfUserId(event.GetInt("userid"));
	if (!IsTrackedPlayer(client) || !IsPlayerAlive(client))
	{
		return;
	}

	float now = GetGameTime();
	g_LastShotTime[client] = now;

	RunAutoShootChecks(client, now);

	if (!g_DetectTrigger)
	{
		return;
	}

	int target = g_CurrentCrosshairTarget[client];
	float attackAge = now - g_LastAttackPressTime[client];
	if (attackAge < 0.0 || attackAge > TRIGGER_SHOT_EVENT_GRACE || g_LastAttackPressTarget[client] != target)
	{
		return;
	}

	if (!IsHostileTarget(client, target))
	{
		return;
	}

	if (!g_TargetAcquireReliable[client])
	{
		return;
	}

	float elapsed = now - g_TargetAcquireTime[client];
	if (elapsed < 0.0 || elapsed > g_CvarTriggerWindow.FloatValue)
	{
		return;
	}

	if (g_TargetAcquireDistance[client] < g_CvarTriggerMinDistance.FloatValue)
	{
		return;
	}

	g_TriggerChain[client] = AdvanceTimedChain(g_TriggerChain[client], g_LastTriggerEventTime[client], now, g_CvarTriggerChainWindow.FloatValue);
	g_LastTriggerEventTime[client] = now;

	DebugLog(DEBUG_LEVEL_VERBOSE, "%N trigger candidate target=%N acquire=%.4f distance=%.1f chain=%d",
		client,
		target,
		elapsed,
		g_TargetAcquireDistance[client],
		g_TriggerChain[client]);

	if (g_TriggerChain[client] >= g_CvarTriggerChainCount.IntValue)
	{
		char detail[192];
		Format(detail, sizeof(detail), "Repeated %.0fms trigger window on %N at %.0f units.",
			elapsed * 1000.0,
			target,
			g_TargetAcquireDistance[client]);

		AddSuspicion(client, g_CvarTriggerScore.FloatValue, "triggerbot", detail);
		g_TriggerChain[client] = 0;
	}
}

public void Event_BulletImpact(Event event, const char[] name, bool dontBroadcast)
{
	if (!g_PluginEnabled || !g_ForensicsGloballyEnabled || g_CvarDebug.IntValue <= 0)
	{
		return;
	}

	int shooter = GetClientOfUserId(event.GetInt("userid"));
	if (!IsTrackedPlayer(shooter) || !IsPlayerAlive(shooter) || !HasForensicWatcher(shooter))
	{
		return;
	}

	int trace = g_ForensicTraceNext[shooter];
	g_ForensicTraceNext[shooter] = (trace + 1) % FORENSIC_TRACE_HISTORY;
	GetClientEyePosition(shooter, g_ForensicTraceStart[shooter][trace]);
	g_ForensicTraceEnd[shooter][trace][0] = event.GetFloat("x");
	g_ForensicTraceEnd[shooter][trace][1] = event.GetFloat("y");
	g_ForensicTraceEnd[shooter][trace][2] = event.GetFloat("z");

	float now = GetGameTime();
	g_ForensicTraceTime[shooter][trace] = now;
	g_ForensicTraceHit[shooter][trace] = g_LastForensicHurtTime[shooter] > 0.0
		&& FloatAbs(now - g_LastForensicHurtTime[shooter]) <= 0.15;
	g_ForensicTraceVictim[shooter][trace] = g_ForensicTraceHit[shooter][trace] ? g_LastForensicHurtVictim[shooter] : 0;
	g_ForensicTraceHitgroup[shooter][trace] = g_ForensicTraceHit[shooter][trace] ? g_LastForensicHurtHitgroup[shooter] : 0;
	g_ForensicTraceDamage[shooter][trace] = g_ForensicTraceHit[shooter][trace] ? g_LastForensicHurtDamage[shooter] : 0;
}

public void Event_PlayerHurt(Event event, const char[] name, bool dontBroadcast)
{
	if (!g_PluginEnabled || !g_ForensicsGloballyEnabled || g_CvarDebug.IntValue <= 0)
	{
		return;
	}

	int attacker = GetClientOfUserId(event.GetInt("attacker"));
	int victim = GetClientOfUserId(event.GetInt("userid"));
	if (!IsTrackedPlayer(attacker) || !IsValidClient(victim) || attacker == victim || !HasForensicWatcher(attacker))
	{
		return;
	}

	float now = GetGameTime();
	int hitgroup = event.GetInt("hitgroup");
	int damage = event.GetInt("dmg_health");
	g_LastForensicHurtTime[attacker] = now;
	g_LastForensicHurtVictim[attacker] = victim;
	g_LastForensicHurtHitgroup[attacker] = hitgroup;
	g_LastForensicHurtDamage[attacker] = damage;

	int trace = (g_ForensicTraceNext[attacker] + FORENSIC_TRACE_HISTORY - 1) % FORENSIC_TRACE_HISTORY;
	if (g_ForensicTraceTime[attacker][trace] > 0.0
		&& FloatAbs(now - g_ForensicTraceTime[attacker][trace]) <= 0.20)
	{
		g_ForensicTraceHit[attacker][trace] = true;
		g_ForensicTraceVictim[attacker][trace] = victim;
		g_ForensicTraceHitgroup[attacker][trace] = hitgroup;
		g_ForensicTraceDamage[attacker][trace] = damage;
	}
}

public void OnSettingsChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	RefreshSettings();
}

public void OnTvNameChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	if (!g_IsSettingTvName)
	{
		RefreshSettings();
	}
}

public void OnSvCheatsChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	g_ClientCvarAuditResumeTime = GetEngineTime() + 30.0;
}

public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon, int &subtype, int &cmdnum, int &tickcount, int &seed, int mouse[2])
{
	if (!g_PluginEnabled || !IsTrackedPlayer(client) || !IsPlayerAlive(client))
	{
		return Plugin_Continue;
	}

	float now = GetGameTime();
	bool onGround = (GetEntityFlags(client) & FL_ONGROUND) != 0;
	bool attackJustPressed = ((buttons & IN_ATTACK) != 0) && ((g_LastButtons[client] & IN_ATTACK) == 0);
	bool jumpJustPressed = ((buttons & IN_JUMP) != 0) && ((g_LastButtons[client] & IN_JUMP) == 0);
	RunUserCmdReuseChecks(client, cmdnum, tickcount, now);
	RunAttackTickRewindChecks(client, attackJustPressed, cmdnum, tickcount, now);
	RunCommandRateChecks(client, now);

	if (onGround && !g_WasOnGround[client])
	{
		g_LastGroundTouchTime[client] = now;
	}
	else if (!onGround && g_WasOnGround[client])
	{
		g_LastAirStartTime[client] = now;
	}

	RunInvalidAngleChecks(client, angles, now);
	RunFastDuckChecks(client, buttons, now);
	RunMicroMoveAntiAimChecks(client, buttons, vel, onGround, now);
	RunSpinbotChecks(client, angles, now);

	float targetDistance = g_CurrentCrosshairDistance[client];
	int target = g_CurrentCrosshairTarget[client];
	bool targetAcquisitionReliable = false;
	bool targetTraceFresh = ShouldTraceTarget(client, attackJustPressed, angles, now);
	if (targetTraceFresh)
	{
		float previousTraceTime = g_LastTargetTraceTime[client];
		target = GetCrosshairTarget(client, angles, targetDistance);
		g_LastTargetTraceTime[client] = now;

		float reliableGap = g_CvarTriggerWindow.FloatValue + g_ServerTickInterval;
		targetAcquisitionReliable = previousTraceTime > 0.0
			&& (now - previousTraceTime) >= 0.0
			&& (now - previousTraceTime) <= reliableGap;
	}
	else if (!g_TargetTraceNeeded)
	{
		target = -1;
		targetDistance = 0.0;
	}

	RunJitterChecks(client, buttons, angles, now);
	if (targetTraceFresh)
	{
		RunAimSnapChecks(client, angles, target, targetDistance, now);
		UpdateTargetTracking(client, target, targetDistance, now, cmdnum, targetAcquisitionReliable);
	}
	RunAimLockChecks(client, buttons, angles, target, targetDistance, now);
	RunBhopChecks(client, jumpJustPressed, onGround, now);

	TrackAttackPress(client, attackJustPressed, target, targetDistance, now, cmdnum);
	StoreRunCmdState(client, buttons, angles, onGround, cmdnum, tickcount, now);

	return Plugin_Continue;
}

public Action Command_Status(int client, int args)
{
	if (args < 1)
	{
		if (client > 0)
		{
			PrintClientStatus(client, client);
		}
		else
		{
			PrintStatusLine(0, "Eclipse enabled=%d combat_surf=%d debug=%d", g_CvarEnable.BoolValue, g_CombatSurfActive, g_CvarDebug.IntValue);
		}

		return Plugin_Handled;
	}

	char pattern[64];
	GetCmdArg(1, pattern, sizeof(pattern));

	int targets[MAXPLAYERS];
	char targetName[MAX_TARGET_LENGTH];
	bool targetNameIsML = false;
	int count = ProcessTargetString(pattern, client, targets, sizeof(targets), COMMAND_FILTER_CONNECTED, targetName, sizeof(targetName), targetNameIsML);
	if (count <= 0)
	{
		if (client > 0)
		{
			ReplyToTargetError(client, count);
		}
		else
		{
			PrintStatusLine(0, "No targets matched \"%s\".", pattern);
		}

		return Plugin_Handled;
	}

	for (int index = 0; index < count; index++)
	{
		PrintClientStatus(client, targets[index]);
	}

	return Plugin_Handled;
}

public Action Command_Reset(int client, int args)
{
	if (args < 1)
	{
		ReplyToCommand(client, "%s Usage: sm_eclipse_reset <target>", CHAT_PREFIX);
		return Plugin_Handled;
	}

	char pattern[64];
	GetCmdArg(1, pattern, sizeof(pattern));

	int targets[MAXPLAYERS];
	char targetName[MAX_TARGET_LENGTH];
	bool targetNameIsML = false;
	int count = ProcessTargetString(pattern, client, targets, sizeof(targets), COMMAND_FILTER_CONNECTED, targetName, sizeof(targetName), targetNameIsML);
	if (count <= 0)
	{
		ReplyToTargetError(client, count);
		return Plugin_Handled;
	}

	for (int index = 0; index < count; index++)
	{
		int target = targets[index];
		ResetClientState(target, true);
		ReplyToCommand(client, "%s Reset Eclipse state for %N.", CHAT_PREFIX, target);
	}

	return Plugin_Handled;
}

public Action Command_TestDetection(int client, int args)
{
	int target = client;
	if (args >= 1)
	{
		char pattern[64];
		GetCmdArg(1, pattern, sizeof(pattern));

		int targets[MAXPLAYERS];
		char targetName[MAX_TARGET_LENGTH];
		bool targetNameIsML = false;
		int count = ProcessTargetString(pattern, client, targets, sizeof(targets), COMMAND_FILTER_CONNECTED | COMMAND_FILTER_NO_BOTS, targetName, sizeof(targetName), targetNameIsML);
		if (count != 1)
		{
			if (client > 0)
			{
				ReplyToTargetError(client, count);
			}
			else
			{
				PrintToServer("[Eclipse] sm_eclipse_test requires one human target.");
			}
			return Plugin_Handled;
		}
		target = targets[0];
	}

	if (!IsTrackedPlayer(target))
	{
		ReplyToCommand(client, "%s Usage: sm_eclipse_test <human target> (target is optional in game).", CHAT_PREFIX);
		return Plugin_Handled;
	}

	char detail[192];
	if (client > 0)
	{
		Format(detail, sizeof(detail), "Harmless admin self-test requested by %N; no score was added and automatic punishment was bypassed.", client);
	}
	else
	{
		strcopy(detail, sizeof(detail), "Harmless self-test requested from the server console; no score was added and automatic punishment was bypassed.");
	}
	AddSuspicion(target, 0.0, "self_test", detail, false);
	ReplyToCommand(client, "%s Test detection recorded for %N. This command can never kick or ban.", CHAT_PREFIX, target);
	return Plugin_Handled;
}

public Action Command_ReloadCfg(int client, int args)
{
	ExecutePluginConfig();
	RefreshSettings();

	if (client > 0)
	{
		ReplyToCommand(client, "%s Reloaded %s.", CHAT_PREFIX, CONFIG_EXEC_PATH);
	}
	else
	{
		PrintToServer("[Eclipse] Reloaded %s.", CONFIG_EXEC_PATH);
	}

	return Plugin_Handled;
}

public Action Command_DebugMenu(int client, int args)
{
	if (client <= 0)
	{
		ReplyToCommand(client, "[Eclipse] The debug menu is only available in game. Use sm_eclipse_status from the server console.");
		return Plugin_Handled;
	}

	ShowDebugMenu(client);
	return Plugin_Handled;
}

public Action Command_SpectatorHud(int client, int args)
{
	if (client <= 0)
	{
		ReplyToCommand(client, "[Eclipse] The spectator HUD is only available in game.");
		return Plugin_Handled;
	}

	g_SpectatorHudEnabled[client] = !g_SpectatorHudEnabled[client];
	if (!g_SpectatorHudEnabled[client])
	{
		ClearSpectatorDebugHud(client);
	}

	ReplyToCommand(client, "%s Spectator debug HUD is now %s. Global debug must be level 1 or 2.",
		CHAT_PREFIX,
		g_SpectatorHudEnabled[client] ? "enabled" : "disabled");
	return Plugin_Handled;
}

public Action Command_Forensics(int client, int args)
{
	if (client <= 0 || !IsValidClient(client))
	{
		ReplyToCommand(client, "[Eclipse] The forensic overlay is only available in game.");
		return Plugin_Handled;
	}

	if (!HasForensicsAccess(client))
	{
		ReplyToCommand(client, "%s You do not have access to the forensic overlay.", CHAT_PREFIX);
		return Plugin_Handled;
	}

	g_ForensicsEnabled[client] = !g_ForensicsEnabled[client];
	if (!g_ForensicsEnabled[client])
	{
		ClearForensicOverlay(client);
	}

	ReplyToCommand(client, "%s Spectator forensics are now %s. You must be dead, spectating, and global debug must be enabled.",
		CHAT_PREFIX,
		g_ForensicsEnabled[client] ? "enabled" : "disabled");
	return Plugin_Handled;
}

void ShowDebugMenu(int client)
{
	if (!IsValidClient(client))
	{
		return;
	}

	char watchLabel[64];
	GetDebugWatchLabel(client, watchLabel, sizeof(watchLabel));

	Menu menu = new Menu(MenuHandler_DebugMain);
	menu.SetTitle("Eclipse Debug | v%s\nEngine: %s | Surf mode: %s\nLive feed: %s",
		PLUGIN_VERSION,
		g_CvarEnable.BoolValue ? "ON" : "OFF",
		g_CombatSurfActive ? "ON" : "OFF",
		watchLabel);

	menu.AddItem("overview", "Server overview");
	menu.AddItem("players", "Player inspector");
	menu.AddItem("detectors", "Detector controls");
	menu.AddItem("guide", "How the detections work");

	char label[96];
	Format(label, sizeof(label), "Spectator HUD: %s", g_SpectatorHudEnabled[client] ? "enabled" : "disabled");
	menu.AddItem("spec_hud", label);
	Format(label, sizeof(label), "Forensics: %s", g_ForensicsEnabled[client] ? "enabled" : "disabled");
	menu.AddItem("forensics", label, HasForensicsAccess(client) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);

	Format(label, sizeof(label), "Live feed: %s (select for all/off)", watchLabel);
	menu.AddItem("watch_all", label);

	int manageDraw = CanManageEclipse(client) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED;
	Format(label, sizeof(label), "Engine: %s (toggle)", g_CvarEnable.BoolValue ? "enabled" : "disabled");
	menu.AddItem("toggle_engine", label, manageDraw);
	Format(label, sizeof(label), "Global debug: level %d (cycle)", g_CvarDebug.IntValue);
	menu.AddItem("debug_level", label, manageDraw);
	menu.AddItem("reload", "Reload eclipse.cfg", manageDraw);
	menu.ExitButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_DebugMain(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (action != MenuAction_Select || !IsValidClient(client))
	{
		return 0;
	}

	char info[32];
	menu.GetItem(item, info, sizeof(info));

	if (StrEqual(info, "overview"))
	{
		ShowDebugOverview(client);
	}
	else if (StrEqual(info, "players"))
	{
		ShowDebugPlayerList(client);
	}
	else if (StrEqual(info, "detectors"))
	{
		ShowDetectorMenu(client);
	}
	else if (StrEqual(info, "guide"))
	{
		ShowDetectionGuide(client);
	}
	else if (StrEqual(info, "spec_hud"))
	{
		g_SpectatorHudEnabled[client] = !g_SpectatorHudEnabled[client];
		if (!g_SpectatorHudEnabled[client])
		{
			ClearSpectatorDebugHud(client);
		}
		ShowDebugMenu(client);
	}
	else if (StrEqual(info, "forensics") && HasForensicsAccess(client))
	{
		g_ForensicsEnabled[client] = !g_ForensicsEnabled[client];
		if (!g_ForensicsEnabled[client])
		{
			ClearForensicOverlay(client);
		}
		ShowDebugMenu(client);
	}
	else if (StrEqual(info, "watch_all"))
	{
		g_DebugWatchUserId[client] = g_DebugWatchUserId[client] == -1 ? 0 : -1;
		ShowDebugMenu(client);
	}
	else if (CanManageEclipse(client) && StrEqual(info, "toggle_engine"))
	{
		g_CvarEnable.SetBool(!g_CvarEnable.BoolValue);
		LogAction(client, -1, "[Eclipse] %L toggled the anti-cheat engine to %d", client, g_CvarEnable.BoolValue);
		ShowDebugMenu(client);
	}
	else if (CanManageEclipse(client) && StrEqual(info, "debug_level"))
	{
		g_CvarDebug.SetInt((g_CvarDebug.IntValue + 1) % 3);
		ShowDebugMenu(client);
	}
	else if (CanManageEclipse(client) && StrEqual(info, "reload"))
	{
		ExecutePluginConfig();
		RefreshSettings();
		PrintToChat(client, "%s Reloaded %s.", CHAT_PREFIX, CONFIG_EXEC_PATH);
		LogAction(client, -1, "[Eclipse] %L reloaded %s from the debug menu", client, CONFIG_EXEC_PATH);
		ShowDebugMenu(client);
	}

	return 0;
}

void ShowDebugOverview(int client)
{
	int playerCount = 0;
	int scoredCount = 0;
	int detectionCount = 0;
	for (int target = 1; target <= MaxClients; target++)
	{
		if (!IsTrackedPlayer(target))
		{
			continue;
		}

		DecaySuspicion(target);
		playerCount++;
		detectionCount += g_DetectionCount[target];
		if (g_SuspicionScore[target] > 0.0)
		{
			scoredCount++;
		}
	}

	char ruleset[32];
	g_CvarRuleset.GetString(ruleset, sizeof(ruleset));

	Menu menu = new Menu(MenuHandler_DebugOverview);
	menu.SetTitle("Eclipse | Server Overview\nEngine: %s | Debug: %d\nRuleset: %s -> %s\nSourceBans++: %s",
		g_CvarEnable.BoolValue ? "enabled" : "disabled",
		g_CvarDebug.IntValue,
		ruleset,
		g_CombatSurfActive ? "combat surf" : "normal",
		HasSourceBansPP() ? "connected" : "fallback");

	char label[128];
	Format(label, sizeof(label), "Players: %d | scored: %d | detections: %d", playerCount, scoredCount, detectionCount);
	menu.AddItem("counts", label, ITEMDRAW_DISABLED);
	Format(label, sizeof(label), "Thresholds: notify %.0f | kick %.0f | ban %.0f",
		g_CvarNotifyThreshold.FloatValue,
		g_CvarKickThreshold.FloatValue,
		g_CvarBanThreshold.FloatValue);
	menu.AddItem("thresholds", label, ITEMDRAW_DISABLED);
	Format(label, sizeof(label), "Score decay: %.1f per minute", g_CvarScoreDecayPerMinute.FloatValue);
	menu.AddItem("decay", label, ITEMDRAW_DISABLED);
	Format(label, sizeof(label), "Interp audit: every %.0fs", g_CvarInterpQueryInterval.FloatValue);
	menu.AddItem("interp", label, ITEMDRAW_DISABLED);
	menu.AddItem("refresh", "Refresh overview");
	menu.ExitBackButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_DebugOverview(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
	}
	else if (action == MenuAction_Select && IsValidClient(client))
	{
		ShowDebugOverview(client);
	}
	else if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && IsValidClient(client))
	{
		ShowDebugMenu(client);
	}

	return 0;
}

void ShowDetectionGuide(int client)
{
	Menu menu = new Menu(MenuHandler_DetectionGuide);
	menu.SetTitle("Eclipse | Detection Guide\nSelect an entry for an in-depth console explanation");
	menu.AddItem("model", "Suspicion score and punishment model");
	menu.AddItem("invalid", "Invalid angles / anti-aim packets");
	menu.AddItem("fastduck", "Impossible fast-duck command flag");
	menu.AddItem("usercmd", "Backward user-command reuse");
	menu.AddItem("tickrewind", "Attack tick rewind / backtrack");
	menu.AddItem("micromove", "Desync anti-aim micro-movement");
	menu.AddItem("cmdrate", "Impossible command throughput");
	menu.AddItem("clientcvar", "Invalid client ConVar audits");
	menu.AddItem("aimsnap", "Aim snap acquisition chains");
	menu.AddItem("spinbot", "Sustained spinbot windows");
	menu.AddItem("jitter", "Alternating anti-aim jitter");
	menu.AddItem("aimlock", "Low-error moving-target aimlock");
	menu.AddItem("autoshoot", "Command-perfect autoshoot");
	menu.AddItem("trigger", "Inhuman trigger reaction");
	menu.AddItem("interp", "Interpolation exploit audits");
	menu.AddItem("bhop", "Perfect bhop macro streaks");
	menu.ExitBackButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_DetectionGuide(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
	}
	else if (action == MenuAction_Select && IsValidClient(client))
	{
		char info[16];
		menu.GetItem(item, info, sizeof(info));
		PrintDetectionGuideEntry(client, info);
		ShowDetectionGuide(client);
	}
	else if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && IsValidClient(client))
	{
		ShowDebugMenu(client);
	}

	return 0;
}

void PrintDetectionGuideEntry(int client, const char[] key)
{
	PrintToConsole(client, " ");
	PrintToConsole(client, "========== Eclipse Detection Guide ==========");

	if (StrEqual(key, "model"))
	{
		PrintToConsole(client, "MODEL: Heuristics first build repeat chains, then completed chains add suspicion score.");
		PrintToConsole(client, "Score decays by %.1f per clean minute. Admin notice %.1f, kick %.1f, ban %.1f (0 disables an action).",
			g_CvarScoreDecayPerMinute.FloatValue,
			g_CvarNotifyThreshold.FloatValue,
			g_CvarKickThreshold.FloatValue,
			g_CvarBanThreshold.FloatValue);
		PrintToConsole(client, "Permanent bans use SourceBans++ when its native is available; otherwise Eclipse uses SourceMod's BanClient fallback.");
	}
	else if (StrEqual(key, "invalid"))
	{
		PrintToConsole(client, "INVALID ANGLES: Scores packets outside legal pitch or configured roll bounds. This is direct packet evidence, not aim quality.");
		PrintToConsole(client, "Current: enabled=%d max_roll=%.1f score=%.1f. Duplicate packets are rate-limited for 0.5 seconds.",
			g_CvarDetectInvalidAngles.BoolValue, g_CvarMaxRoll.FloatValue, g_CvarInvalidAngleScore.FloatValue);
	}
	else if (StrEqual(key, "fastduck"))
	{
		PrintToConsole(client, "FAST DUCK: Detects repeated client-sent IN_BULLRUSH bits used by anti-duck-delay cheats. The engine may use the bit internally after command receipt, so Eclipse requires a client-command chain instead of scoring one sample.");
		PrintToConsole(client, "Current: enabled=%d, %d samples within %.1fs add %.1f score, cooldown %.1fs. This packet check remains active in combat surf.",
			g_CvarDetectFastDuck.BoolValue, g_CvarFastDuckChainCount.IntValue,
			g_CvarFastDuckChainWindow.FloatValue, g_CvarFastDuckScore.FloatValue,
			g_CvarFastDuckCooldown.FloatValue);
	}
	else if (StrEqual(key, "usercmd"))
	{
		PrintToConsole(client, "USERCMD REUSE: Detects repeated command numbers moving backward during an uninterrupted alive command stream. Spawn, death, invalid commands, and one-second timeouts reset continuity.");
		PrintToConsole(client, "Current: enabled=%d, %d regressions within %.1fs add %.1f score. Eclipse records evidence but never mutates or blocks the command.",
			g_CvarDetectUserCmdReuse.BoolValue, g_CvarUserCmdReuseChainCount.IntValue,
			g_CvarUserCmdReuseChainWindow.FloatValue, g_CvarUserCmdReuseScore.FloatValue);
	}
	else if (StrEqual(key, "tickrewind"))
	{
		PrintToConsole(client, "ATTACK TICK REWIND: Detects repeated shot commands whose tick_count jumps backward relative to the immediately preceding continuous command. Normal latency alone does not create this local regression.");
		PrintToConsole(client, "Current: enabled=%d rewind>=%.1fms, %d samples within %.1fs add %.1f score. The rule scales from the live server tick interval.",
			g_CvarDetectAttackTickRewind.BoolValue, g_CvarAttackTickRewindMinMs.FloatValue,
			g_CvarAttackTickRewindChainCount.IntValue, g_CvarAttackTickRewindChainWindow.FloatValue,
			g_CvarAttackTickRewindScore.FloatValue);
	}
	else if (StrEqual(key, "micromove"))
	{
		PrintToConsole(client, "MICRO-MOVE ANTI-AIM: Detects a long uninterrupted sequence of exact 1.01/2.97 forward-move values alternating direction while nearly stationary. Broad small movement and controller input are ignored.");
		PrintToConsole(client, "Current: enabled=%d window>=%.2fs, samples>=%d add %.1f score with a %.1fs cooldown.",
			g_CvarDetectMicroMoveAntiAim.BoolValue, g_CvarMicroMoveWindow.FloatValue,
			g_CvarMicroMoveMinSamples.IntValue, g_CvarMicroMoveScore.FloatValue,
			g_CvarMicroMoveCooldown.FloatValue);
	}
	else if (StrEqual(key, "cmdrate"))
	{
		PrintToConsole(client, "COMMAND RATE: Uses server tick time as a replenishing command-credit budget. It measures command throughput, never player velocity, so legal ramp boosts and surf speed are irrelevant.");
		PrintToConsole(client, "Current: enabled=%d, %.1fs burst credit, %d exhausted samples within %.1fs add %.1f score; latency changes above %.1fms discard the chain.",
			g_CvarDetectCommandRate.BoolValue, g_CvarCommandRateBurstSeconds.FloatValue,
			g_CvarCommandRateChainCount.IntValue, g_CvarCommandRateChainWindow.FloatValue,
			g_CvarCommandRateScore.FloatValue, g_CvarCommandRateLatencyTolerance.FloatValue * 1000.0);
	}
	else if (StrEqual(key, "clientcvar"))
	{
		PrintToConsole(client, "CLIENT CVARS: Randomizes a complete pass through cheat-protected rendering and sound settings after a player has been connected for 30 seconds.");
		PrintToConsole(client, "Current: query every %.1fs, %d invalid responses within %.0fs add %.1f score. Failed or unsupported queries never add score.",
			g_CvarClientCvarQueryInterval.FloatValue, g_CvarClientCvarChainCount.IntValue,
			g_CvarClientCvarChainWindow.FloatValue, g_CvarClientCvarScore.FloatValue);
	}
	else if (StrEqual(key, "aimsnap"))
	{
		PrintToConsole(client, "AIM SNAP: Requires a large single-command angle change that lands on a newly acquired hostile target at meaningful range.");
		PrintToConsole(client, "Current: angle>=%.1f distance>=%.0f repeated %d times within %.1fs adds %.1f score.",
			g_CvarAimSnapAngle.FloatValue, g_CvarAimSnapMinDistance.FloatValue, g_CvarAimSnapChainCount.IntValue,
			g_CvarAimSnapChainWindow.FloatValue, g_CvarAimSnapScore.FloatValue);
	}
	else if (StrEqual(key, "spinbot"))
	{
		PrintToConsole(client, "SPINBOT: Accumulates continuous yaw and pitch movement, then evaluates average yaw speed and yaw-to-pitch dominance.");
		PrintToConsole(client, "Current: %.2fs window, yaw>=%.0f deg/s, ratio>=%.1f, %d windows within %.1fs adds %.1f score.",
			g_CvarSpinbotMinWindow.FloatValue, g_CvarSpinbotMinYawRate.FloatValue, g_CvarSpinbotYawPitchRatio.FloatValue,
			g_CvarSpinbotChainCount.IntValue, g_CvarSpinbotChainWindow.FloatValue, g_CvarSpinbotScore.FloatValue);
	}
	else if (StrEqual(key, "jitter"))
	{
		PrintToConsole(client, "JITTER: Looks for large yaw changes that repeatedly reverse direction while pitch stays stable. Active/recent shooting suppresses samples.");
		PrintToConsole(client, "Current: yaw>=%.1f pitch<=%.1f, %d reversals within %.1fs adds %.1f score.",
			g_CvarJitterMinYaw.FloatValue, g_CvarJitterMaxPitch.FloatValue, g_CvarJitterChainCount.IntValue,
			g_CvarJitterChainWindow.FloatValue, g_CvarJitterScore.FloatValue);
	}
	else if (StrEqual(key, "aimlock"))
	{
		PrintToConsole(client, "AIMLOCK: Measures average angular error while tracking a sufficiently fast and far-moving hostile target during or just after firing.");
		PrintToConsole(client, "Current: %.2fs track, error<=%.2f, distance>=%.0f, target speed>=%.0f, travel>=%.0f; %d chains add %.1f.",
			g_CvarAimLockWindow.FloatValue, g_CvarAimLockMaxError.FloatValue, g_CvarAimLockMinDistance.FloatValue,
			g_CvarAimLockMinTargetSpeed.FloatValue, g_CvarAimLockMinTargetTravel.FloatValue,
			g_CvarAimLockChainCount.IntValue, g_CvarAimLockScore.FloatValue);
	}
	else if (StrEqual(key, "autoshoot"))
	{
		PrintToConsole(client, "AUTOSHOOT: Correlates a fresh hostile-target acquisition, the attack press command, and a real weapon_fire event.");
		PrintToConsole(client, "Current: distance>=%.0f, attack within %d command(s), %d events within %.1fs adds %.1f score.",
			g_CvarAutoShootMinDistance.FloatValue, g_CvarAutoShootMaxCmdGap.IntValue, g_CvarAutoShootChainCount.IntValue,
			g_CvarAutoShootChainWindow.FloatValue, g_CvarAutoShootScore.FloatValue);
	}
	else if (StrEqual(key, "trigger"))
	{
		PrintToConsole(client, "TRIGGERBOT: Requires a fresh attack edge and real weapon_fire almost immediately after a hostile enters the crosshair. Held spray is ignored.");
		PrintToConsole(client, "Current: reaction<=%.1fms, distance>=%.0f, %d events within %.1fs adds %.1f score.",
			g_CvarTriggerWindow.FloatValue * 1000.0, g_CvarTriggerMinDistance.FloatValue, g_CvarTriggerChainCount.IntValue,
			g_CvarTriggerChainWindow.FloatValue, g_CvarTriggerScore.FloatValue);
	}
	else if (StrEqual(key, "interp"))
	{
		PrintToConsole(client, "INTERP: Reads the server engine's m_fLerpTime value used for lag compensation. Queried client settings are retained for validation and evidence.");
		PrintToConsole(client, "HUD: lerp is the engine value in milliseconds, ratio follows server clamp rules, and Hertz comes from the server tick interval. A Valve-matching calculation is used only if m_fLerpTime is unavailable.");
		PrintToConsole(client, "Current: audit every %.0fs, effective interp<=%.3f, ratio %.1f..%.1f; %d audits add %.1f score. No-lerp completions add %.1f.",
			g_CvarInterpQueryInterval.FloatValue, g_CvarInterpMaxValue.FloatValue, g_CvarInterpMinRatio.FloatValue,
			g_CvarInterpMaxRatio.FloatValue, g_CvarInterpChainCount.IntValue, g_CvarInterpScore.FloatValue,
			g_CvarInterpNoLerpScore.FloatValue);
	}
	else if (StrEqual(key, "bhop"))
	{
		PrintToConsole(client, "BHOP: Counts repeated jump presses within the perfect landing window. It is disabled for combat surf, server auto-bhop, and excessive speed.");
		PrintToConsole(client, "Current: landing window<=%.1fms, air time>=%.2fs, streak=%d, max speed=%.0f adds %.1f score. Combat surf active=%d.",
			g_CvarBhopPerfectWindow.FloatValue * 1000.0, g_CvarBhopMinAirTime.FloatValue,
			g_CvarBhopChainCount.IntValue, g_CvarBhopMaxSpeed.FloatValue, g_CvarBhopScore.FloatValue, g_CombatSurfActive);
	}

	PrintToConsole(client, "=============================================");
	PrintToChat(client, "%s Detailed detection explanation printed to your console.", CHAT_PREFIX);
}

void ShowDebugPlayerList(int client)
{
	Menu menu = new Menu(MenuHandler_DebugPlayerList);
	menu.SetTitle("Eclipse | Player Inspector\nScore | flags | last detector");

	int playerCount = 0;
	for (int target = 1; target <= MaxClients; target++)
	{
		if (!IsTrackedPlayer(target))
		{
			continue;
		}

		DecaySuspicion(target);
		char info[16];
		IntToString(GetClientUserId(target), info, sizeof(info));

		char lastDetector[32];
		strcopy(lastDetector, sizeof(lastDetector), g_DetectionCount[target] > 0 ? g_LastDetector[target] : "clean");

		char label[128];
		Format(label, sizeof(label), "%N | %.1f | %d | %s",
			target,
			g_SuspicionScore[target],
			g_DetectionCount[target],
			lastDetector);
		menu.AddItem(info, label);
		playerCount++;
	}

	if (playerCount == 0)
	{
		menu.AddItem("none", "No human players are connected", ITEMDRAW_DISABLED);
	}

	menu.ExitBackButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_DebugPlayerList(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
	}
	else if (action == MenuAction_Select && IsValidClient(client))
	{
		char info[16];
		menu.GetItem(item, info, sizeof(info));
		g_DebugSelectedUserId[client] = StringToInt(info);
		ShowDebugPlayer(client);
	}
	else if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && IsValidClient(client))
	{
		ShowDebugMenu(client);
	}

	return 0;
}

void ShowDebugPlayer(int client)
{
	int target = GetClientOfUserId(g_DebugSelectedUserId[client]);
	if (!IsTrackedPlayer(target))
	{
		PrintToChat(client, "%s That player is no longer available.", CHAT_PREFIX);
		ShowDebugPlayerList(client);
		return;
	}

	DecaySuspicion(target);
	char lastLabel[64];
	if (g_DetectionCount[target] > 0)
	{
		Format(lastLabel, sizeof(lastLabel), "%s, %.1fs ago", g_LastDetector[target], GetGameTime() - g_LastDetectionTime[target]);
	}
	else
	{
		strcopy(lastLabel, sizeof(lastLabel), "none");
	}

	Menu menu = new Menu(MenuHandler_DebugPlayer);
	menu.SetTitle("Eclipse | %N\nScore: %.1f | detections: %d\nLast: %s\nChains S:%d P:%d J:%d L:%d A:%d T:%d I:%d B:%d C:%d U:%d R:%d F:%d",
		target,
		g_SuspicionScore[target],
		g_DetectionCount[target],
		lastLabel,
		g_SnapChain[target],
		g_SpinChain[target],
		g_JitterChain[target],
		g_AimLockChain[target],
		g_AutoShootChain[target],
		g_TriggerChain[target],
		g_InterpChain[target],
		g_BhopPerfectStreak[target],
		g_ClientCvarInvalidChain[target],
		g_UserCmdReuseChain[target],
		g_CommandRateChain[target],
		g_LastFastDuckTime[target] > 0.0);

	menu.AddItem("report", "Print detailed report to console");
	char watchLabel[96];
	Format(watchLabel, sizeof(watchLabel), "%s live detections for this player",
		g_DebugWatchUserId[client] == GetClientUserId(target) ? "Stop watching" : "Watch");
	menu.AddItem("watch", watchLabel);
	menu.AddItem("reset", "Clear score and evidence", CanManageEclipse(client) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
	menu.ExitBackButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

public int MenuHandler_DebugPlayer(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && IsValidClient(client))
	{
		ShowDebugPlayerList(client);
		return 0;
	}

	if (action != MenuAction_Select || !IsValidClient(client))
	{
		return 0;
	}

	int target = GetClientOfUserId(g_DebugSelectedUserId[client]);
	if (!IsTrackedPlayer(target))
	{
		PrintToChat(client, "%s That player is no longer available.", CHAT_PREFIX);
		ShowDebugPlayerList(client);
		return 0;
	}

	char info[16];
	menu.GetItem(item, info, sizeof(info));
	if (StrEqual(info, "report"))
	{
		PrintClientStatus(client, target);
	}
	else if (StrEqual(info, "watch"))
	{
		int userId = GetClientUserId(target);
		g_DebugWatchUserId[client] = g_DebugWatchUserId[client] == userId ? 0 : userId;
		PrintToChat(client, "%s Live detection watch for %N is now %s.",
			CHAT_PREFIX,
			target,
			g_DebugWatchUserId[client] == userId ? "on" : "off");
	}
	else if (StrEqual(info, "reset") && CanManageEclipse(client))
	{
		LogAction(client, target, "[Eclipse] %L cleared anti-cheat evidence for %L", client, target);
		ResetClientState(target, true);
		PrintToChat(client, "%s Cleared score and evidence for %N.", CHAT_PREFIX, target);
	}

	ShowDebugPlayer(client);
	return 0;
}

void ShowDetectorMenu(int client)
{
	Menu menu = new Menu(MenuHandler_Detectors);
	menu.SetTitle("Eclipse | Detectors\n%s",
		CanManageEclipse(client) ? "Select a detector to toggle it" : "View only; root access toggles detectors");

	AddDetectorMenuItem(menu, client, "invalid", "Invalid angles", g_CvarDetectInvalidAngles);
	AddDetectorMenuItem(menu, client, "fastduck", "Fast duck command", g_CvarDetectFastDuck);
	AddDetectorMenuItem(menu, client, "tickrewind", "Attack tick rewind", g_CvarDetectAttackTickRewind);
	AddDetectorMenuItem(menu, client, "micromove", "Anti-aim micro-move", g_CvarDetectMicroMoveAntiAim);
	AddDetectorMenuItem(menu, client, "clientcvar", "Invalid client ConVars", g_CvarDetectClientCvars);
	AddDetectorMenuItem(menu, client, "aimsnap", "Aim snap", g_CvarDetectAimSnap);
	AddDetectorMenuItem(menu, client, "spinbot", "Spinbot", g_CvarDetectSpinbot);
	AddDetectorMenuItem(menu, client, "jitter", "Anti-aim jitter", g_CvarDetectJitter);
	AddDetectorMenuItem(menu, client, "aimlock", "Aimlock", g_CvarDetectAimLock);
	AddDetectorMenuItem(menu, client, "autoshoot", "Autoshoot", g_CvarDetectAutoShoot);
	AddDetectorMenuItem(menu, client, "trigger", "Triggerbot", g_CvarDetectTrigger);
	AddDetectorMenuItem(menu, client, "interp", "Interp exploit", g_CvarDetectInterpExploit);
	AddDetectorMenuItem(menu, client, "bhop", "Bhop macro", g_CvarDetectBhopMacro);
	menu.ExitBackButton = true;
	menu.Display(client, MENU_TIME_FOREVER);
}

void AddDetectorMenuItem(Menu menu, int client, const char[] key, const char[] name, ConVar detector)
{
	char label[96];
	Format(label, sizeof(label), "[%s] %s", detector.BoolValue ? "ON" : "OFF", name);
	menu.AddItem(key, label, CanManageEclipse(client) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);
}

public int MenuHandler_Detectors(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
		return 0;
	}

	if (action == MenuAction_Cancel && item == MenuCancel_ExitBack && IsValidClient(client))
	{
		ShowDebugMenu(client);
		return 0;
	}

	if (action != MenuAction_Select || !IsValidClient(client) || !CanManageEclipse(client))
	{
		return 0;
	}

	char info[16];
	menu.GetItem(item, info, sizeof(info));
	ConVar detector = GetDetectorConVar(info);
	if (detector != null)
	{
		detector.SetBool(!detector.BoolValue);
		LogAction(client, -1, "[Eclipse] %L toggled detector %s to %d", client, info, detector.BoolValue);
	}

	ShowDetectorMenu(client);
	return 0;
}

ConVar GetDetectorConVar(const char[] key)
{
	if (StrEqual(key, "invalid")) return g_CvarDetectInvalidAngles;
	if (StrEqual(key, "fastduck")) return g_CvarDetectFastDuck;
	if (StrEqual(key, "tickrewind")) return g_CvarDetectAttackTickRewind;
	if (StrEqual(key, "micromove")) return g_CvarDetectMicroMoveAntiAim;
	if (StrEqual(key, "clientcvar")) return g_CvarDetectClientCvars;
	if (StrEqual(key, "aimsnap")) return g_CvarDetectAimSnap;
	if (StrEqual(key, "spinbot")) return g_CvarDetectSpinbot;
	if (StrEqual(key, "jitter")) return g_CvarDetectJitter;
	if (StrEqual(key, "aimlock")) return g_CvarDetectAimLock;
	if (StrEqual(key, "autoshoot")) return g_CvarDetectAutoShoot;
	if (StrEqual(key, "trigger")) return g_CvarDetectTrigger;
	if (StrEqual(key, "interp")) return g_CvarDetectInterpExploit;
	if (StrEqual(key, "bhop")) return g_CvarDetectBhopMacro;
	return null;
}

bool CanManageEclipse(int client)
{
	return client > 0 && CheckCommandAccess(client, "sm_eclipse_manage", ADMFLAG_ROOT, true);
}

void GetDebugWatchLabel(int client, char[] buffer, int maxLength)
{
	if (g_DebugWatchUserId[client] == -1)
	{
		strcopy(buffer, maxLength, "all players");
		return;
	}

	int target = GetClientOfUserId(g_DebugWatchUserId[client]);
	if (IsTrackedPlayer(target))
	{
		Format(buffer, maxLength, "%N", target);
		return;
	}

	g_DebugWatchUserId[client] = 0;
	strcopy(buffer, maxLength, "off");
}

void HookCoreConVars()
{
	g_CvarTvName = FindConVar("tv_name");
	g_CvarFriendlyFire = FindConVar("mp_friendlyfire");
	g_CvarTeammatesAreEnemies = FindConVar("mp_teammates_are_enemies");
	g_CvarSvAirAccelerate = FindConVar("sv_airaccelerate");
	g_CvarSvAutoBunnyHopping = FindConVar("sv_autobunnyhopping");
	g_CvarSvEnableBunnyHopping = FindConVar("sv_enablebunnyhopping");
	g_CvarSvMinUpdateRate = FindConVar("sv_minupdaterate");
	g_CvarSvMaxUpdateRate = FindConVar("sv_maxupdaterate");
	g_CvarSvClientMinInterpRatio = FindConVar("sv_client_min_interp_ratio");
	g_CvarSvClientMaxInterpRatio = FindConVar("sv_client_max_interp_ratio");
	g_CvarSvCheats = FindConVar("sv_cheats");

	if (g_CvarTvName != null)
	{
		g_CvarTvName.AddChangeHook(OnTvNameChanged);
	}

	if (g_CvarSvAirAccelerate != null)
	{
		g_CvarSvAirAccelerate.AddChangeHook(OnSettingsChanged);
	}

	if (g_CvarSvAutoBunnyHopping != null)
	{
		g_CvarSvAutoBunnyHopping.AddChangeHook(OnSettingsChanged);
	}

	if (g_CvarSvEnableBunnyHopping != null)
	{
		g_CvarSvEnableBunnyHopping.AddChangeHook(OnSettingsChanged);
	}

	if (g_CvarSvCheats != null)
	{
		g_CvarSvCheats.AddChangeHook(OnSvCheatsChanged);
	}
}

void ExecutePluginConfig()
{
	if (g_IsExecutingPluginConfig)
	{
		return;
	}

	g_IsExecutingPluginConfig = true;
	ServerCommand("exec %s", CONFIG_EXEC_PATH);
	ServerExecute();
	g_IsExecutingPluginConfig = false;
}

void RefreshInterpAuditTimer()
{
	bool shouldRun = g_PluginEnabled && g_DetectInterpExploit;
	float interval = g_CvarInterpQueryInterval.FloatValue;
	if (shouldRun == g_InterpAuditTimerEnabled
		&& (!shouldRun || (g_InterpAuditTimer != null && FloatAbs(interval - g_InterpAuditTimerInterval) < 0.001)))
	{
		return;
	}

	if (g_InterpAuditTimer != null)
	{
		delete g_InterpAuditTimer;
		g_InterpAuditTimer = null;
	}

	g_InterpAuditTimerEnabled = shouldRun;
	g_InterpAuditTimerInterval = interval;

	if (!shouldRun)
	{
		return;
	}

	g_InterpAuditTimer = CreateTimer(interval, Timer_InterpAudit, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

void RefreshClientCvarAuditTimer()
{
	bool shouldRun = g_PluginEnabled && g_DetectClientCvars;
	float interval = g_CvarClientCvarQueryInterval.FloatValue;
	if (shouldRun == g_ClientCvarAuditTimerEnabled
		&& (!shouldRun || (g_ClientCvarAuditTimer != null && FloatAbs(interval - g_ClientCvarAuditTimerInterval) < 0.001)))
	{
		return;
	}

	StopClientCvarAuditTimer();
	g_ClientCvarAuditTimerEnabled = shouldRun;
	g_ClientCvarAuditTimerInterval = interval;

	if (shouldRun)
	{
		g_ClientCvarAuditTimer = CreateTimer(interval, Timer_ClientCvarAudit, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	}
}

public Action Timer_InterpAudit(Handle timer, any data)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		QueueInterpAuditForClient(client);
	}

	return Plugin_Continue;
}

public Action Timer_ClientCvarAudit(Handle timer, any data)
{
	if ((g_CvarSvCheats != null && g_CvarSvCheats.BoolValue)
		|| GetEngineTime() < g_ClientCvarAuditResumeTime)
	{
		return Plugin_Continue;
	}

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsTrackedPlayer(client) || GetClientTime(client) < 30.0)
		{
			continue;
		}

		int queryPosition = g_ClientCvarQueryIndex[client];
		int queryIndex = g_ClientCvarQueryOrder[client][queryPosition];
		g_ClientCvarQueryIndex[client]++;
		if (g_ClientCvarQueryIndex[client] >= CLIENT_CVAR_QUERY_COUNT)
		{
			g_ClientCvarQueryIndex[client] = 0;
			ShuffleClientCvarQueryOrder(client);
		}
		int context = (GetClientUserId(client) << 8) | queryIndex;
		QueryClientConVar(client, g_ClientCvarQueryNames[queryIndex], OnClientCvarQueryFinished, context);
	}

	return Plugin_Continue;
}

void ShuffleClientCvarQueryOrder(int client)
{
	for (int index = 0; index < CLIENT_CVAR_QUERY_COUNT; index++)
	{
		g_ClientCvarQueryOrder[client][index] = index;
	}

	for (int index = CLIENT_CVAR_QUERY_COUNT - 1; index > 0; index--)
	{
		int swapIndex = GetRandomInt(0, index);
		int value = g_ClientCvarQueryOrder[client][index];
		g_ClientCvarQueryOrder[client][index] = g_ClientCvarQueryOrder[client][swapIndex];
		g_ClientCvarQueryOrder[client][swapIndex] = value;
	}
}

public void OnClientCvarQueryFinished(QueryCookie cookie, int client, ConVarQueryResult result,
	const char[] cvarName, const char[] cvarValue, any context)
{
	int queryIndex = context & 0xff;
	int queryUserId = context >> 8;
	if (!g_PluginEnabled || !g_DetectClientCvars || !IsTrackedPlayer(client)
		|| GetClientOfUserId(queryUserId) != client
		|| queryIndex < 0 || queryIndex >= CLIENT_CVAR_QUERY_COUNT
		|| !StrEqual(cvarName, g_ClientCvarQueryNames[queryIndex], false))
	{
		return;
	}

	if (result != ConVarQuery_Okay
		|| (g_CvarSvCheats != null && g_CvarSvCheats.BoolValue)
		|| GetEngineTime() < g_ClientCvarAuditResumeTime)
	{
		return;
	}

	float expectedValue = StrEqual(cvarName, "r_drawothermodels", false) ? 1.0 : 0.0;
	float receivedValue;
	if (StringToFloatEx(cvarValue, receivedValue) != 0 && FloatAbs(receivedValue - expectedValue) <= 0.001)
	{
		return;
	}

	float now = GetGameTime();
	g_ClientCvarInvalidChain[client] = AdvanceTimedChain(
		g_ClientCvarInvalidChain[client],
		g_LastClientCvarInvalidTime[client],
		now,
		g_CvarClientCvarChainWindow.FloatValue);
	g_LastClientCvarInvalidTime[client] = now;

	char cleanValue[32];
	CopyCleanConVarValue(cvarValue, cleanValue, sizeof(cleanValue));
	DebugLog(DEBUG_LEVEL_VERBOSE, "%N invalid client cvar candidate %s=%s expected=%.0f chain=%d",
		client,
		cvarName,
		cleanValue,
		expectedValue,
		g_ClientCvarInvalidChain[client]);

	if (g_ClientCvarInvalidChain[client] >= g_CvarClientCvarChainCount.IntValue)
	{
		char detail[192];
		Format(detail, sizeof(detail), "Repeated invalid client ConVar %s=%s (expected %.0f).",
			cvarName,
			cleanValue,
			expectedValue);
		AddSuspicion(client, g_CvarClientCvarScore.FloatValue, "invalid_cvar", detail);
		g_ClientCvarInvalidChain[client] = 0;
	}
}

void CopyCleanConVarValue(const char[] input, char[] output, int maxLength)
{
	strcopy(output, maxLength, input);
	for (int i = 0; output[i] != '\0'; i++)
	{
		if (output[i] < 32 || output[i] > 126)
		{
			output[i] = '?';
		}
	}
}

public Action Timer_DebugSpectatorHud(Handle timer, any data)
{
	if (g_CvarDebug.IntValue <= 0)
	{
		for (int client = 1; client <= MaxClients; client++)
		{
			if (IsClientInGame(client))
			{
				ClearSpectatorDebugHud(client);
				ClearForensicOverlay(client);
			}
		}
		return Plugin_Continue;
	}

	for (int admin = 1; admin <= MaxClients; admin++)
	{
		if (!IsClientInGame(admin) || IsFakeClient(admin))
		{
			continue;
		}

		bool canViewHud = g_CvarDebug.IntValue > 0
			&& g_SpectatorHudEnabled[admin]
			&& CheckCommandAccess(admin, "sm_eclipse_status", ADMFLAG_GENERIC, true);
		bool canViewForensics = CanViewForensics(admin);
		int target = (canViewHud || canViewForensics) ? GetSpectatedPlayer(admin) : 0;
		if (!IsTrackedPlayer(target))
		{
			ClearSpectatorDebugHud(admin);
			ClearForensicOverlay(admin);
			continue;
		}

		if (canViewHud)
		{
			ShowSpectatorDebugHud(admin, target);
		}
		else
		{
			ClearSpectatorDebugHud(admin);
		}

		if (canViewForensics)
		{
			ShowForensicOverlay(admin, target);
		}
		else
		{
			ClearForensicOverlay(admin);
		}
	}

	return Plugin_Continue;
}

int GetSpectatedPlayer(int client)
{
	if (!IsValidClient(client) || IsPlayerAlive(client))
	{
		return 0;
	}

	int observerMode = GetEntProp(client, Prop_Send, "m_iObserverMode");
	if (observerMode != OBS_MODE_IN_EYE && observerMode != OBS_MODE_CHASE)
	{
		return 0;
	}

	int target = GetEntPropEnt(client, Prop_Send, "m_hObserverTarget");
	return IsTrackedPlayer(target) ? target : 0;
}

void ShowSpectatorDebugHud(int admin, int target)
{
	if (g_DebugHudSyncPrimary == null)
	{
		return;
	}

	DecaySuspicion(target);
	QueueInterpAuditForClient(target);
	float score = g_SuspicionScore[target];

	char kickThreshold[16];
	char banThreshold[16];
	FormatDebugThreshold(g_CvarKickThreshold.FloatValue, kickThreshold, sizeof(kickThreshold));
	FormatDebugThreshold(g_CvarBanThreshold.FloatValue, banThreshold, sizeof(banThreshold));

	char lastDetection[64];
	if (g_DetectionCount[target] > 0)
	{
		Format(lastDetection, sizeof(lastDetection), "%s %.1fs ago",
			g_LastDetector[target],
			GetGameTime() - g_LastDetectionTime[target]);
	}
	else
	{
		strcopy(lastDetection, sizeof(lastDetection), "none");
	}

	char fastDuckStatus[8];
	strcopy(fastDuckStatus, sizeof(fastDuckStatus), g_LastFastDuckTime[target] > 0.0 ? "seen" : "clear");

	char shotAge[16];
	if (g_LastShotTime[target] > 0.0)
	{
		Format(shotAge, sizeof(shotAge), "%.2fs", GetGameTime() - g_LastShotTime[target]);
	}
	else
	{
		strcopy(shotAge, sizeof(shotAge), "none");
	}

	char crosshairTarget[20];
	int aimedAt = g_CurrentCrosshairTarget[target];
	if (IsHostileTarget(target, aimedAt))
	{
		Format(crosshairTarget, sizeof(crosshairTarget), "%N %.0fu", aimedAt, g_CurrentCrosshairDistance[target]);
	}
	else
	{
		strcopy(crosshairTarget, sizeof(crosshairTarget), "none");
	}

	float effectiveInterp = GetAuthoritativeClientLerp(target);
	float effectiveRatio = GetEffectiveClientInterpRatio(target);
	float serverTickRate = GetServerTickRate();

	char evidence[20];
	CopyDebugEvidence(target, evidence, sizeof(evidence));

	char panel[512];
	Format(panel, sizeof(panel),
		"eclipse | %N\nrisk %.1f flags %d | notice %.0f kick %s ban %s\nlast %s\nsnap %d/%d lock %d/%d | spin %d/%d jitter %d/%d duck %s\nfire auto %d/%d trig %d/%d shot %s\nrewind %d/%d micro %d/%d | reuse %d/%d rate %d/%d\nnet %.1fms ratio %.2f %.0fhz | interp %d/%d cvar %d/%d\nmove %.0fu bhop %d/%d surf %s\nview %s | p %.1f y %.1f\nevidence %s",
		target,
		score,
		g_DetectionCount[target],
		g_CvarNotifyThreshold.FloatValue,
		kickThreshold,
		banThreshold,
		lastDetection,
		g_SnapChain[target], g_CvarAimSnapChainCount.IntValue,
		g_AimLockChain[target], g_CvarAimLockChainCount.IntValue,
		g_SpinChain[target], g_CvarSpinbotChainCount.IntValue,
		g_JitterChain[target], g_CvarJitterChainCount.IntValue,
		fastDuckStatus,
		g_AutoShootChain[target], g_CvarAutoShootChainCount.IntValue,
		g_TriggerChain[target], g_CvarTriggerChainCount.IntValue,
		shotAge,
		g_AttackTickRewindChain[target], g_CvarAttackTickRewindChainCount.IntValue,
		g_MicroMoveSamples[target], g_CvarMicroMoveMinSamples.IntValue,
		g_UserCmdReuseChain[target], g_CvarUserCmdReuseChainCount.IntValue,
		g_CommandRateChain[target], g_CvarCommandRateChainCount.IntValue,
		effectiveInterp * 1000.0,
		effectiveRatio,
		serverTickRate,
		g_InterpChain[target], g_CvarInterpChainCount.IntValue,
		g_ClientCvarInvalidChain[target], g_CvarClientCvarChainCount.IntValue,
		GetHorizontalSpeed(target),
		g_BhopPerfectStreak[target], g_CvarBhopChainCount.IntValue,
		g_CombatSurfActive ? "on" : "off",
		crosshairTarget,
		g_LastAngles[target][0],
		g_LastAngles[target][1],
		evidence);

	int red = 235;
	int green = 248;
	int blue = 255;
	if ((g_CvarKickThreshold.FloatValue > 0.0 && score >= g_CvarKickThreshold.FloatValue)
		|| (g_CvarBanThreshold.FloatValue > 0.0 && score >= g_CvarBanThreshold.FloatValue))
	{
		red = 255;
		green = 120;
		blue = 110;
	}
	else if (g_CvarNotifyThreshold.FloatValue > 0.0 && score >= g_CvarNotifyThreshold.FloatValue)
	{
		red = 255;
		green = 224;
		blue = 110;
	}
	float hudX = g_CvarHudX.FloatValue;
	SetHudTextParams(hudX, 0.06, DEBUG_HUD_HOLD_TIME, red, green, blue, 255, 0, 0.0, 0.0, 0.0);
	ShowSyncHudText(admin, g_DebugHudSyncPrimary, "%s", panel);
	g_SpectatorHudVisible[admin] = true;
}

void ClearSpectatorDebugHud(int client)
{
	if (!IsValidClient(client) || !g_SpectatorHudVisible[client])
	{
		return;
	}

	if (g_DebugHudSyncPrimary != null)
	{
		ClearSyncHud(client, g_DebugHudSyncPrimary);
	}
	g_SpectatorHudVisible[client] = false;
}

bool HasForensicsAccess(int client)
{
	return IsValidClient(client)
		&& CheckCommandAccess(client, "sm_eclipse_forensics", ADMFLAG_BAN, true);
}

bool CanViewForensics(int client)
{
	return g_PluginEnabled
		&& g_ForensicsGloballyEnabled
		&& g_CvarDebug.IntValue > 0
		&& g_ForensicsEnabled[client]
		&& HasForensicsAccess(client)
		&& !IsPlayerAlive(client);
}

bool HasForensicWatcher(int target)
{
	for (int admin = 1; admin <= MaxClients; admin++)
	{
		if (CanViewForensics(admin) && GetSpectatedPlayer(admin) == target)
		{
			return true;
		}
	}

	return false;
}

void ShowForensicOverlay(int admin, int suspect)
{
	if (g_ForensicBeamModel <= 0)
	{
		g_ForensicBeamModel = PrecacheModel(FORENSIC_BEAM_MATERIAL, true);
	}

	float aimAngles[3];
	if (g_HasLastAngles[suspect])
	{
		aimAngles[0] = g_LastAngles[suspect][0];
		aimAngles[1] = g_LastAngles[suspect][1];
		aimAngles[2] = g_LastAngles[suspect][2];
	}
	else
	{
		GetClientEyeAngles(suspect, aimAngles);
	}

	float aimError;
	float targetDistance;
	bool targetVisible;
	int candidate = FindClosestForensicTarget(suspect, aimAngles, aimError, targetDistance, targetVisible);

	float eyePosition[3];
	float forwardVector[3];
	float right[3];
	float up[3];
	float aimEnd[3];
	GetClientEyePosition(suspect, eyePosition);
	GetAngleVectors(aimAngles, forwardVector, right, up);
	float rayLength = g_CvarForensicsMaxDistance.FloatValue < 4096.0
		? g_CvarForensicsMaxDistance.FloatValue
		: 4096.0;
	ScaleVector(forwardVector, rayLength);
	AddVectors(eyePosition, forwardVector, aimEnd);
	int aimColor[4] = {80, 205, 255, 190};
	SendForensicBeam(admin, eyePosition, aimEnd, aimColor, g_CvarForensicsBeamWidth.FloatValue * 0.55);

	if (IsHostileTarget(suspect, candidate))
	{
		DrawForensicPlayerGuides(admin, candidate, targetVisible);
		EnsureForensicGlow(admin, suspect, candidate, targetVisible);
	}
	else
	{
		RemoveForensicGlow(admin);
	}

	int lastHitTrace = -1;
	int traceCount = DrawRecentForensicTraces(admin, suspect, lastHitTrace);
	ShowForensicHud(admin, suspect, candidate, aimError, targetDistance, targetVisible, traceCount, lastHitTrace);
}

int FindClosestForensicTarget(int suspect, const float aimAngles[3], float &aimError, float &targetDistance, bool &targetVisible)
{
	int closest = 0;
	aimError = g_CvarForensicsMaxAngle.FloatValue;
	targetDistance = 0.0;
	targetVisible = false;

	float suspectEye[3];
	GetClientEyePosition(suspect, suspectEye);
	for (int target = 1; target <= MaxClients; target++)
	{
		if (!IsHostileTarget(suspect, target))
		{
			continue;
		}

		float targetEye[3];
		GetClientEyePosition(target, targetEye);
		float distance = GetVectorDistance(suspectEye, targetEye);
		if (distance > g_CvarForensicsMaxDistance.FloatValue)
		{
			continue;
		}

		float error = GetAimErrorToTarget(suspect, aimAngles, targetEye);
		if (error > aimError)
		{
			continue;
		}

		closest = target;
		aimError = error;
		targetDistance = distance;
	}

	if (closest > 0)
	{
		targetVisible = IsForensicTargetVisible(suspect, closest);
	}

	return closest;
}

bool IsForensicTargetVisible(int suspect, int target)
{
	float start[3];
	float end[3];
	GetClientEyePosition(suspect, start);
	GetClientEyePosition(target, end);
	TR_TraceRayFilter(start, end, MASK_SHOT, RayType_EndPoint, TraceFilter_IgnoreSelf, suspect);
	return !TR_DidHit() || TR_GetEntityIndex() == target;
}

void DrawForensicPlayerGuides(int admin, int target, bool visible)
{
	float origin[3];
	float mins[3] = {-16.0, -16.0, 0.0};
	float maxs[3] = {16.0, 16.0, 72.0};
	GetClientAbsOrigin(target, origin);
	if (HasEntProp(target, Prop_Send, "m_vecMins"))
	{
		GetEntPropVector(target, Prop_Send, "m_vecMins", mins);
	}
	if (HasEntProp(target, Prop_Send, "m_vecMaxs"))
	{
		GetEntPropVector(target, Prop_Send, "m_vecMaxs", maxs);
	}

	int visibleColor[4] = {80, 255, 145, 210};
	int occludedColor[4] = {255, 80, 80, 210};
	if (visible)
	{
		DrawForensicBox(admin, origin, mins, maxs, visibleColor, g_CvarForensicsBeamWidth.FloatValue);
	}
	else
	{
		DrawForensicBox(admin, origin, mins, maxs, occludedColor, g_CvarForensicsBeamWidth.FloatValue);
	}

	int guideColor[4] = {255, 220, 95, 185};
	float head[3];
	float headMins[3] = {-4.5, -4.5, -4.5};
	float headMaxs[3] = {4.5, 4.5, 5.5};
	GetClientEyePosition(target, head);
	DrawForensicBox(admin, head, headMins, headMaxs, guideColor, g_CvarForensicsBeamWidth.FloatValue * 0.65);

	float height = maxs[2] - mins[2];
	float chest[3];
	chest[0] = origin[0];
	chest[1] = origin[1];
	chest[2] = origin[2] + mins[2] + (height * 0.66);
	TE_SetupBeamRingPoint(chest, 1.0, 8.0, g_ForensicBeamModel, 0, 0, 0, 0.55,
		g_CvarForensicsBeamWidth.FloatValue * 0.55, 0.0, guideColor, 0, FBEAM_FADEOUT);
	TE_SendToClient(admin);

	float pelvis[3];
	pelvis[0] = origin[0];
	pelvis[1] = origin[1];
	pelvis[2] = origin[2] + mins[2] + (height * 0.42);
	TE_SetupBeamRingPoint(pelvis, 1.0, 7.0, g_ForensicBeamModel, 0, 0, 0, 0.55,
		g_CvarForensicsBeamWidth.FloatValue * 0.55, 0.0, guideColor, 0, FBEAM_FADEOUT);
	TE_SendToClient(admin);
}

void DrawForensicBox(int admin, const float center[3], const float mins[3], const float maxs[3], const int color[4], float width)
{
	float corner[8][3];
	for (int point = 0; point < 8; point++)
	{
		corner[point][0] = center[0] + ((point & 1) != 0 ? maxs[0] : mins[0]);
		corner[point][1] = center[1] + ((point & 2) != 0 ? maxs[1] : mins[1]);
		corner[point][2] = center[2] + ((point & 4) != 0 ? maxs[2] : mins[2]);
	}

	SendForensicBeam(admin, corner[0], corner[1], color, width);
	SendForensicBeam(admin, corner[0], corner[2], color, width);
	SendForensicBeam(admin, corner[1], corner[3], color, width);
	SendForensicBeam(admin, corner[2], corner[3], color, width);
	SendForensicBeam(admin, corner[4], corner[5], color, width);
	SendForensicBeam(admin, corner[4], corner[6], color, width);
	SendForensicBeam(admin, corner[5], corner[7], color, width);
	SendForensicBeam(admin, corner[6], corner[7], color, width);
	SendForensicBeam(admin, corner[0], corner[4], color, width);
	SendForensicBeam(admin, corner[1], corner[5], color, width);
	SendForensicBeam(admin, corner[2], corner[6], color, width);
	SendForensicBeam(admin, corner[3], corner[7], color, width);
}

int DrawRecentForensicTraces(int admin, int suspect, int &lastHitTrace)
{
	int traceColor[4] = {255, 165, 70, 210};
	int hitColor[4] = {80, 255, 135, 230};
	float now = GetGameTime();
	float newestHitTime = 0.0;
	int count = 0;
	for (int trace = 0; trace < FORENSIC_TRACE_HISTORY; trace++)
	{
		float age = now - g_ForensicTraceTime[suspect][trace];
		if (g_ForensicTraceTime[suspect][trace] <= 0.0
			|| age < 0.0
			|| age > g_CvarForensicsTraceLifetime.FloatValue)
		{
			continue;
		}

		count++;
		if (g_ForensicTraceHit[suspect][trace])
		{
			SendForensicBeam(admin, g_ForensicTraceStart[suspect][trace], g_ForensicTraceEnd[suspect][trace],
				hitColor, g_CvarForensicsBeamWidth.FloatValue * 1.35);
			TE_SetupBeamRingPoint(g_ForensicTraceEnd[suspect][trace], 1.0, 7.0, g_ForensicBeamModel, 0,
				0, 0, 0.55, g_CvarForensicsBeamWidth.FloatValue, 0.0, hitColor, 0, FBEAM_FADEOUT);
			TE_SendToClient(admin);
			if (g_ForensicTraceTime[suspect][trace] > newestHitTime)
			{
				newestHitTime = g_ForensicTraceTime[suspect][trace];
				lastHitTrace = trace;
			}
		}
		else
		{
			SendForensicBeam(admin, g_ForensicTraceStart[suspect][trace], g_ForensicTraceEnd[suspect][trace],
				traceColor, g_CvarForensicsBeamWidth.FloatValue);
		}
		DrawForensicImpactCross(admin, g_ForensicTraceEnd[suspect][trace],
			g_ForensicTraceHit[suspect][trace] ? hitColor : traceColor);
	}

	return count;
}

void DrawForensicImpactCross(int admin, const float position[3], const int color[4])
{
	float start[3];
	float end[3];
	for (int axis = 0; axis < 3; axis++)
	{
		start[0] = position[0];
		start[1] = position[1];
		start[2] = position[2];
		end[0] = position[0];
		end[1] = position[1];
		end[2] = position[2];
		start[axis] -= 3.0;
		end[axis] += 3.0;
		SendForensicBeam(admin, start, end, color, g_CvarForensicsBeamWidth.FloatValue * 0.75);
	}
}

void SendForensicBeam(int admin, const float start[3], const float end[3], const int color[4], float width)
{
	if (g_ForensicBeamModel <= 0 || !IsValidClient(admin))
	{
		return;
	}

	TE_SetupBeamPoints(start, end, g_ForensicBeamModel, 0, 0, 0, 0.55, width, width, 0, 0.0, color, 0);
	TE_SendToClient(admin);
}

void ShowForensicHud(int admin, int suspect, int candidate, float aimError, float targetDistance,
	bool targetVisible, int traceCount, int lastHitTrace)
{
	char candidateText[52];
	if (IsHostileTarget(suspect, candidate))
	{
		Format(candidateText, sizeof(candidateText), "%N | %.2f deg | %.0fu | %s",
			candidate,
			aimError,
			targetDistance,
			targetVisible ? "visible" : "occluded");
	}
	else
	{
		Format(candidateText, sizeof(candidateText), "none within %.0f deg", g_CvarForensicsMaxAngle.FloatValue);
	}

	char hitText[52];
	if (lastHitTrace >= 0)
	{
		char hitgroup[24];
		GetForensicHitgroupName(g_ForensicTraceHitgroup[suspect][lastHitTrace], hitgroup, sizeof(hitgroup));
		int victim = g_ForensicTraceVictim[suspect][lastHitTrace];
		if (IsValidClient(victim))
		{
			Format(hitText, sizeof(hitText), "%N %s %d dmg", victim, hitgroup, g_ForensicTraceDamage[suspect][lastHitTrace]);
		}
		else
		{
			Format(hitText, sizeof(hitText), "%s %d dmg", hitgroup, g_ForensicTraceDamage[suspect][lastHitTrace]);
		}
	}
	else
	{
		strcopy(hitText, sizeof(hitText), "none");
	}

	char panel[240];
	Format(panel, sizeof(panel),
		"forensics | %N\ncandidate %s\ntraces %d | hit %s\ncyan aim | orange path | green hit | red hidden",
		suspect,
		candidateText,
		traceCount,
		hitText);
	float hudX = g_CvarHudX.FloatValue;
	if (g_ForensicHudSync != null)
	{
		SetHudTextParams(hudX, 0.48, DEBUG_HUD_HOLD_TIME, 242, 248, 250, 255, 0, 0.0, 0.0, 0.0);
		ShowSyncHudText(admin, g_ForensicHudSync, "%s", panel);
	}
	g_ForensicHudVisible[admin] = true;
}

void GetForensicHitgroupName(int hitgroup, char[] buffer, int maxLength)
{
	switch (hitgroup)
	{
		case 1: strcopy(buffer, maxLength, "head");
		case 2: strcopy(buffer, maxLength, "chest");
		case 3: strcopy(buffer, maxLength, "stomach");
		case 4: strcopy(buffer, maxLength, "left arm");
		case 5: strcopy(buffer, maxLength, "right arm");
		case 6: strcopy(buffer, maxLength, "left leg");
		case 7: strcopy(buffer, maxLength, "right leg");
		default: strcopy(buffer, maxLength, "body");
	}
}

void ClearForensicOverlay(int client)
{
	if (IsValidClient(client) && g_ForensicHudVisible[client])
	{
		if (g_ForensicHudSync != null)
		{
			ClearSyncHud(client, g_ForensicHudSync);
		}
	}

	g_ForensicHudVisible[client] = false;
	RemoveForensicGlow(client);
}

void EnsureForensicGlow(int admin, int suspect, int target, bool visible)
{
	int entity = g_ForensicGlowEntityRef[admin] != 0
		? EntRefToEntIndex(g_ForensicGlowEntityRef[admin])
		: -1;
	int targetUserId = GetClientUserId(target);
	if (entity > MaxClients && IsValidEntity(entity)
		&& g_ForensicGlowSuspectUserId[admin] == GetClientUserId(suspect)
		&& g_ForensicGlowTargetUserId[admin] == targetUserId)
	{
		UpdateForensicGlowColor(entity, visible);
		return;
	}

	RemoveForensicGlow(admin);
	char model[PLATFORM_MAX_PATH];
	GetClientModel(target, model, sizeof(model));
	entity = CreateEntityByName("prop_dynamic_glow");
	if (entity <= MaxClients || entity >= FORENSIC_ENTITY_LIMIT)
	{
		if (entity > MaxClients && IsValidEntity(entity))
		{
			RemoveEntity(entity);
		}
		return;
	}

	DispatchKeyValue(entity, "model", model);
	DispatchKeyValue(entity, "solid", "0");
	DispatchKeyValue(entity, "spawnflags", "256");
	DispatchKeyValue(entity, "disableshadows", "1");
	DispatchKeyValue(entity, "disablereceiveshadows", "1");
	DispatchKeyValue(entity, "glowenabled", "1");
	DispatchKeyValue(entity, "glowdist", "10000");
	DispatchKeyValue(entity, "glowstyle", "0");
	g_ForensicGlowOwnerUserId[entity] = GetClientUserId(admin);
	g_ForensicGlowEntityRef[admin] = EntIndexToEntRef(entity);
	g_ForensicGlowSuspectUserId[admin] = GetClientUserId(suspect);
	g_ForensicGlowTargetUserId[admin] = targetUserId;
	SDKHook(entity, SDKHook_SetTransmit, Hook_ForensicGlowTransmit);
	if (!DispatchSpawn(entity))
	{
		RemoveForensicGlow(admin);
		return;
	}
	ActivateEntity(entity);
	SetEntityRenderMode(entity, RENDER_TRANSCOLOR);
	SetEntityRenderColor(entity, 255, 255, 255, 0);
	if (HasEntProp(entity, Prop_Send, "m_bShouldGlow"))
	{
		SetEntProp(entity, Prop_Send, "m_bShouldGlow", 1);
	}
	if (HasEntProp(entity, Prop_Send, "m_nGlowStyle"))
	{
		SetEntProp(entity, Prop_Send, "m_nGlowStyle", 0);
	}
	if (HasEntProp(entity, Prop_Send, "m_flGlowMaxDist"))
	{
		SetEntPropFloat(entity, Prop_Send, "m_flGlowMaxDist", 10000.0);
	}

	if (HasEntProp(entity, Prop_Send, "m_CollisionGroup"))
	{
		SetEntProp(entity, Prop_Send, "m_CollisionGroup", 11);
	}
	if (HasEntProp(entity, Prop_Send, "m_fEffects"))
	{
		SetEntProp(entity, Prop_Send, "m_fEffects",
			EF_BONEMERGE | EF_BONEMERGE_FASTCULL | EF_NOSHADOW | EF_NORECEIVESHADOW | EF_PARENT_ANIMATES);
	}

	float origin[3];
	GetClientAbsOrigin(target, origin);
	TeleportEntity(entity, origin, NULL_VECTOR, NULL_VECTOR);
	SetVariantString("!activator");
	AcceptEntityInput(entity, "SetParent", target, entity);
	UpdateForensicGlowColor(entity, visible);
}

void UpdateForensicGlowColor(int entity, bool visible)
{
	int color[4] = {255, 80, 80, 255};
	if (visible)
	{
		color[0] = 80;
		color[1] = 255;
		color[2] = 145;
	}
	SetVariantColor(color);
	AcceptEntityInput(entity, "SetGlowColor");
	AcceptEntityInput(entity, "StartGlowing");
}

public Action Hook_ForensicGlowTransmit(int entity, int client)
{
	if (entity <= MaxClients || entity >= FORENSIC_ENTITY_LIMIT
		|| !IsValidClient(client)
		|| g_ForensicGlowOwnerUserId[entity] != GetClientUserId(client))
	{
		return Plugin_Handled;
	}

	int suspect = GetClientOfUserId(g_ForensicGlowSuspectUserId[client]);
	int target = GetClientOfUserId(g_ForensicGlowTargetUserId[client]);
	return CanViewForensics(client) && GetSpectatedPlayer(client) == suspect && IsHostileTarget(suspect, target)
		? Plugin_Continue
		: Plugin_Handled;
}

void RemoveForensicGlow(int admin)
{
	if (admin < 1 || admin > MaxClients)
	{
		return;
	}

	int entity = g_ForensicGlowEntityRef[admin] != 0
		? EntRefToEntIndex(g_ForensicGlowEntityRef[admin])
		: -1;
	g_ForensicGlowEntityRef[admin] = 0;
	g_ForensicGlowSuspectUserId[admin] = 0;
	g_ForensicGlowTargetUserId[admin] = 0;
	if (entity > MaxClients && entity < FORENSIC_ENTITY_LIMIT && IsValidEntity(entity))
	{
		g_ForensicGlowOwnerUserId[entity] = 0;
		SDKUnhook(entity, SDKHook_SetTransmit, Hook_ForensicGlowTransmit);
		RemoveEntity(entity);
	}
}

void RemoveAllForensicGlows()
{
	for (int admin = 1; admin <= MaxClients; admin++)
	{
		RemoveForensicGlow(admin);
	}
}

void FormatDebugThreshold(float value, char[] buffer, int maxLength)
{
	if (value <= 0.0)
	{
		strcopy(buffer, maxLength, "off");
	}
	else
	{
		Format(buffer, maxLength, "%.0f", value);
	}
}

void CopyDebugEvidence(int client, char[] buffer, int maxLength)
{
	if (g_DetectionCount[client] <= 0)
	{
		strcopy(buffer, maxLength, "none yet");
		return;
	}

	strcopy(buffer, maxLength, g_LastDetectionDetail[client]);
	int length = strlen(buffer);
	if (length >= maxLength - 1 && maxLength >= 4)
	{
		buffer[maxLength - 4] = '.';
		buffer[maxLength - 3] = '.';
		buffer[maxLength - 2] = '.';
		buffer[maxLength - 1] = '\0';
	}
}

float GetHorizontalSpeed(int client)
{
	float velocity[3];
	GetEntPropVector(client, Prop_Data, "m_vecAbsVelocity", velocity);
	return SquareRoot((velocity[0] * velocity[0]) + (velocity[1] * velocity[1]));
}

float GetServerTickRate()
{
	return g_ServerTickInterval > 0.0 ? 1.0 / g_ServerTickInterval : 0.0;
}

float GetEffectiveClientUpdateRate(int client)
{
	float updateRate = g_ClientUpdateRateValue[client];
	if (g_CvarSvMinUpdateRate != null && g_CvarSvMaxUpdateRate != null)
	{
		float minimum = float(g_CvarSvMinUpdateRate.IntValue);
		float maximum = float(g_CvarSvMaxUpdateRate.IntValue);
		if (updateRate < minimum)
		{
			updateRate = minimum;
		}
		if (updateRate > maximum)
		{
			updateRate = maximum;
		}
	}

	return updateRate;
}

float GetEffectiveClientInterpRatio(int client)
{
	float ratio = g_ClientInterpRatioValue[client];
	if (ratio == 0.0)
	{
		ratio = 1.0;
	}

	if (g_CvarSvClientMinInterpRatio != null
		&& g_CvarSvClientMaxInterpRatio != null
		&& g_CvarSvClientMinInterpRatio.FloatValue != -1.0)
	{
		float minimum = g_CvarSvClientMinInterpRatio.FloatValue;
		float maximum = g_CvarSvClientMaxInterpRatio.FloatValue;
		if (ratio < minimum)
		{
			ratio = minimum;
		}
		if (ratio > maximum)
		{
			ratio = maximum;
		}
	}

	return ratio;
}

float GetCalculatedClientInterp(int client)
{
	if (!g_ClientInterpolateEnabled[client])
	{
		return 0.0;
	}

	float updateRate = GetEffectiveClientUpdateRate(client);
	if (updateRate <= 0.0)
	{
		return g_ClientInterpValue[client];
	}

	float ratioInterp = GetEffectiveClientInterpRatio(client) / updateRate;
	return g_ClientInterpValue[client] > ratioInterp ? g_ClientInterpValue[client] : ratioInterp;
}

float GetAuthoritativeClientLerp(int client)
{
	if (HasEntProp(client, Prop_Data, "m_fLerpTime"))
	{
		float engineLerp = GetEntPropFloat(client, Prop_Data, "m_fLerpTime");
		if (engineLerp >= 0.0)
		{
			return engineLerp;
		}
	}

	return GetCalculatedClientInterp(client);
}

float GetConservativeMinimumServerLerp()
{
	float maximumUpdateRate = 0.0;
	if (g_CvarSvMaxUpdateRate != null && g_CvarSvMaxUpdateRate.IntValue > 0)
	{
		maximumUpdateRate = float(g_CvarSvMaxUpdateRate.IntValue);
	}
	else
	{
		maximumUpdateRate = GetServerTickRate();
	}

	if (maximumUpdateRate <= 0.0)
	{
		return 0.0;
	}

	float minimumRatio = 1.0;
	if (g_CvarSvClientMinInterpRatio != null && g_CvarSvClientMaxInterpRatio != null)
	{
		minimumRatio = g_CvarSvClientMinInterpRatio.FloatValue;
		if (minimumRatio <= 0.0)
		{
			return 0.0;
		}
	}

	return minimumRatio / maximumUpdateRate;
}

public Action Timer_InterpAuditClient(Handle timer, any userid)
{
	int client = GetClientOfUserId(userid);
	if (!IsTrackedPlayer(client))
	{
		return Plugin_Stop;
	}

	QueueInterpAuditForClient(client);
	return Plugin_Stop;
}

void QueueInterpAuditForClient(int client)
{
	if (!g_PluginEnabled || !g_DetectInterpExploit || !IsTrackedPlayer(client))
	{
		return;
	}

	float now = GetGameTime();
	if (g_LastInterpAuditRequestTime[client] > 0.0 && (now - g_LastInterpAuditRequestTime[client]) < 5.0)
	{
		return;
	}

	g_LastInterpAuditRequestTime[client] = now;
	g_InterpQueryMask[client] = 0;
	int contextBase = GetClientUserId(client) << 8;
	QueryClientConVar(client, "cl_interpolate", OnInterpQueryFinished, contextBase | view_as<int>(InterpQuery_Interpolate));
	QueryClientConVar(client, "cl_interp", OnInterpQueryFinished, contextBase | view_as<int>(InterpQuery_Interp));
	QueryClientConVar(client, "cl_interp_ratio", OnInterpQueryFinished, contextBase | view_as<int>(InterpQuery_Ratio));
	QueryClientConVar(client, "cl_updaterate", OnInterpQueryFinished, contextBase | view_as<int>(InterpQuery_UpdateRate));
}

public void OnInterpQueryFinished(QueryCookie cookie, int client, ConVarQueryResult result, const char[] cvarName, const char[] cvarValue, any value)
{
	int queryKind = value & 0xff;
	int queryUserId = value >> 8;
	if (!IsTrackedPlayer(client) || GetClientOfUserId(queryUserId) != client
		|| queryKind < view_as<int>(InterpQuery_Interpolate)
		|| queryKind > view_as<int>(InterpQuery_UpdateRate))
	{
		return;
	}

	if (result != ConVarQuery_Okay)
	{
		g_InterpQueryMask[client] = 0;
		return;
	}

	switch (view_as<InterpQueryKind>(queryKind))
	{
		case InterpQuery_Interpolate:
		{
			g_ClientInterpolateEnabled[client] = StringToInt(cvarValue) != 0;
			g_InterpQueryMask[client] |= INTERP_QUERY_MASK_INTERPOLATE;
		}

		case InterpQuery_Interp:
		{
			g_ClientInterpValue[client] = StringToFloat(cvarValue);
			g_InterpQueryMask[client] |= INTERP_QUERY_MASK_INTERP;
		}

		case InterpQuery_Ratio:
		{
			g_ClientInterpRatioValue[client] = StringToFloat(cvarValue);
			g_InterpQueryMask[client] |= INTERP_QUERY_MASK_RATIO;
		}

		case InterpQuery_UpdateRate:
		{
			g_ClientUpdateRateValue[client] = StringToFloat(cvarValue);
			g_InterpQueryMask[client] |= INTERP_QUERY_MASK_UPDATERATE;
		}
	}

	if (g_InterpQueryMask[client] == INTERP_QUERY_MASK_ALL)
	{
		EvaluateInterpAudit(client);
		g_InterpQueryMask[client] = 0;
	}
}

void EvaluateInterpAudit(int client)
{
	float effectiveUpdateRate = GetEffectiveClientUpdateRate(client);
	if (effectiveUpdateRate <= 0.0)
	{
		return;
	}

	float effectiveRatio = GetEffectiveClientInterpRatio(client);
	float calculatedInterp = GetCalculatedClientInterp(client);
	bool engineLerpAvailable = HasEntProp(client, Prop_Data, "m_fLerpTime");
	float effectiveInterp = GetAuthoritativeClientLerp(client);
	float minimumLerp = GetConservativeMinimumServerLerp();
	bool noLerp = g_CvarInterpDetectNoLerp.BoolValue
		&& minimumLerp >= 0.005
		&& effectiveInterp < (minimumLerp * g_CvarInterpNoLerpTolerance.FloatValue);
	bool ratioOutsideLimits = effectiveRatio < g_CvarInterpMinRatio.FloatValue
		|| effectiveRatio > g_CvarInterpMaxRatio.FloatValue;

	bool suspicious = !g_ClientInterpolateEnabled[client]
		|| ratioOutsideLimits
		|| noLerp
		|| effectiveInterp > g_CvarInterpMaxValue.FloatValue;
	if (!suspicious)
	{
		return;
	}

	float now = GetGameTime();
	g_InterpChain[client] = AdvanceTimedChain(g_InterpChain[client], g_LastInterpEventTime[client], now, g_CvarInterpChainWindow.FloatValue);
	g_LastInterpEventTime[client] = now;
	char reason[24];
	if (!g_ClientInterpolateEnabled[client])
	{
		strcopy(reason, sizeof(reason), "interpolate_off");
	}
	else if (noLerp)
	{
		strcopy(reason, sizeof(reason), "no_lerp");
	}
	else if (ratioOutsideLimits)
	{
		strcopy(reason, sizeof(reason), "ratio");
	}
	else
	{
		strcopy(reason, sizeof(reason), "high_lerp");
	}

	DebugLog(DEBUG_LEVEL_VERBOSE, "%N interp candidate reason=%s enabled=%d source=%s actual_lerp=%.4f minimum_lerp=%.4f calculated_lerp=%.4f raw_ratio=%.2f effective_ratio=%.2f effective_rate=%.1f server_hz=%.1f chain=%d",
		client,
		reason,
		g_ClientInterpolateEnabled[client],
		engineLerpAvailable ? "engine" : "fallback",
		effectiveInterp,
		minimumLerp,
		calculatedInterp,
		g_ClientInterpRatioValue[client],
		effectiveRatio,
		effectiveUpdateRate,
		GetServerTickRate(),
		g_InterpChain[client]);

	if (g_InterpChain[client] >= g_CvarInterpChainCount.IntValue)
	{
		char detail[192];
		Format(detail, sizeof(detail), "Suspicious %s actual=%.1fms minimum=%.1fms source=%s calculated=%.1fms ratio=%.2f/%.2f rate=%.1f server=%.1fHz.",
			reason,
			effectiveInterp * 1000.0,
			minimumLerp * 1000.0,
			engineLerpAvailable ? "engine" : "fallback",
			calculatedInterp * 1000.0,
			g_ClientInterpRatioValue[client],
			effectiveRatio,
			effectiveUpdateRate,
			GetServerTickRate());

		AddSuspicion(client,
			noLerp ? g_CvarInterpNoLerpScore.FloatValue : g_CvarInterpScore.FloatValue,
			noLerp ? "no_lerp" : "interp_exploit",
			detail);
		g_InterpChain[client] = 0;
	}
}
void HookSettingsConVars()
{
	HookSettingConVar(g_CvarEnable);
	HookSettingConVar(g_CvarDebug);
	HookSettingConVar(g_CvarRuleset);
	HookSettingConVar(g_CvarSurfPrefix);
	HookSettingConVar(g_CvarAutoSurfAirAccelerate);
	HookSettingConVar(g_CvarScoreDecayPerMinute);
	HookSettingConVar(g_CvarNotifyThreshold);
	HookSettingConVar(g_CvarKickThreshold);
	HookSettingConVar(g_CvarBanThreshold);
	HookSettingConVar(g_CvarRenameGotv);
	HookSettingConVar(g_CvarGotvName);
	HookSettingConVar(g_CvarForensicsEnable);
	HookSettingConVar(g_CvarForensicsMaxAngle);
	HookSettingConVar(g_CvarForensicsMaxDistance);
	HookSettingConVar(g_CvarForensicsTraceLifetime);
	HookSettingConVar(g_CvarForensicsBeamWidth);
	HookSettingConVar(g_CvarTargetTraceInterval);
	HookSettingConVar(g_CvarDetectInvalidAngles);
	HookSettingConVar(g_CvarInvalidAngleScore);
	HookSettingConVar(g_CvarMaxRoll);
	HookSettingConVar(g_CvarDetectAimSnap);
	HookSettingConVar(g_CvarAimSnapAngle);
	HookSettingConVar(g_CvarAimSnapMinDistance);
	HookSettingConVar(g_CvarAimSnapChainWindow);
	HookSettingConVar(g_CvarAimSnapChainCount);
	HookSettingConVar(g_CvarAimSnapScore);
	HookSettingConVar(g_CvarDetectSpinbot);
	HookSettingConVar(g_CvarSpinbotMinWindow);
	HookSettingConVar(g_CvarSpinbotMinYawRate);
	HookSettingConVar(g_CvarSpinbotYawPitchRatio);
	HookSettingConVar(g_CvarSpinbotChainWindow);
	HookSettingConVar(g_CvarSpinbotChainCount);
	HookSettingConVar(g_CvarSpinbotScore);
	HookSettingConVar(g_CvarDetectJitter);
	HookSettingConVar(g_CvarJitterMinYaw);
	HookSettingConVar(g_CvarJitterMaxPitch);
	HookSettingConVar(g_CvarJitterChainWindow);
	HookSettingConVar(g_CvarJitterChainCount);
	HookSettingConVar(g_CvarJitterScore);
	HookSettingConVar(g_CvarDetectAimLock);
	HookSettingConVar(g_CvarAimLockWindow);
	HookSettingConVar(g_CvarAimLockMaxError);
	HookSettingConVar(g_CvarAimLockMinDistance);
	HookSettingConVar(g_CvarAimLockMinTargetSpeed);
	HookSettingConVar(g_CvarAimLockMinTargetTravel);
	HookSettingConVar(g_CvarAimLockRecentShotWindow);
	HookSettingConVar(g_CvarAimLockChainWindow);
	HookSettingConVar(g_CvarAimLockChainCount);
	HookSettingConVar(g_CvarAimLockScore);
	HookSettingConVar(g_CvarDetectAutoShoot);
	HookSettingConVar(g_CvarAutoShootMinDistance);
	HookSettingConVar(g_CvarAutoShootMaxCmdGap);
	HookSettingConVar(g_CvarAutoShootChainWindow);
	HookSettingConVar(g_CvarAutoShootChainCount);
	HookSettingConVar(g_CvarAutoShootScore);
	HookSettingConVar(g_CvarDetectInterpExploit);
	HookSettingConVar(g_CvarInterpQueryInterval);
	HookSettingConVar(g_CvarInterpMaxValue);
	HookSettingConVar(g_CvarInterpMinRatio);
	HookSettingConVar(g_CvarInterpMaxRatio);
	HookSettingConVar(g_CvarInterpDetectNoLerp);
	HookSettingConVar(g_CvarInterpNoLerpTolerance);
	HookSettingConVar(g_CvarInterpNoLerpScore);
	HookSettingConVar(g_CvarInterpChainWindow);
	HookSettingConVar(g_CvarInterpChainCount);
	HookSettingConVar(g_CvarInterpScore);
	HookSettingConVar(g_CvarDetectTrigger);
	HookSettingConVar(g_CvarTriggerWindow);
	HookSettingConVar(g_CvarTriggerMinDistance);
	HookSettingConVar(g_CvarTriggerChainWindow);
	HookSettingConVar(g_CvarTriggerChainCount);
	HookSettingConVar(g_CvarTriggerScore);
	HookSettingConVar(g_CvarDetectBhopMacro);
	HookSettingConVar(g_CvarBhopPerfectWindow);
	HookSettingConVar(g_CvarBhopChainCount);
	HookSettingConVar(g_CvarBhopScore);
	HookSettingConVar(g_CvarBhopMaxSpeed);
	HookSettingConVar(g_CvarBhopMinAirTime);
	HookSettingConVar(g_CvarDetectFastDuck);
	HookSettingConVar(g_CvarFastDuckScore);
	HookSettingConVar(g_CvarFastDuckCooldown);
	HookSettingConVar(g_CvarFastDuckChainWindow);
	HookSettingConVar(g_CvarFastDuckChainCount);
	HookSettingConVar(g_CvarDetectUserCmdReuse);
	HookSettingConVar(g_CvarUserCmdReuseChainWindow);
	HookSettingConVar(g_CvarUserCmdReuseChainCount);
	HookSettingConVar(g_CvarUserCmdReuseScore);
	HookSettingConVar(g_CvarDetectAttackTickRewind);
	HookSettingConVar(g_CvarAttackTickRewindMinMs);
	HookSettingConVar(g_CvarAttackTickRewindChainWindow);
	HookSettingConVar(g_CvarAttackTickRewindChainCount);
	HookSettingConVar(g_CvarAttackTickRewindScore);
	HookSettingConVar(g_CvarAttackTickRewindCooldown);
	HookSettingConVar(g_CvarDetectMicroMoveAntiAim);
	HookSettingConVar(g_CvarMicroMoveWindow);
	HookSettingConVar(g_CvarMicroMoveMinSamples);
	HookSettingConVar(g_CvarMicroMoveScore);
	HookSettingConVar(g_CvarMicroMoveCooldown);
	HookSettingConVar(g_CvarDetectCommandRate);
	HookSettingConVar(g_CvarCommandRateBurstSeconds);
	HookSettingConVar(g_CvarCommandRateLatencyTolerance);
	HookSettingConVar(g_CvarCommandRateChainWindow);
	HookSettingConVar(g_CvarCommandRateChainCount);
	HookSettingConVar(g_CvarCommandRateScore);
	HookSettingConVar(g_CvarCommandRateCooldown);
	HookSettingConVar(g_CvarDetectClientCvars);
	HookSettingConVar(g_CvarClientCvarQueryInterval);
	HookSettingConVar(g_CvarClientCvarChainWindow);
	HookSettingConVar(g_CvarClientCvarChainCount);
	HookSettingConVar(g_CvarClientCvarScore);
}

void HookSettingConVar(ConVar convar)
{
	if (convar != null)
	{
		convar.AddChangeHook(OnSettingsChanged);
	}
}

void RefreshSettings()
{
	g_PluginEnabled = g_CvarEnable.BoolValue;
	g_DetectInvalidAngles = g_CvarDetectInvalidAngles.BoolValue;
	g_DetectAimSnap = g_CvarDetectAimSnap.BoolValue;
	g_DetectSpinbot = g_CvarDetectSpinbot.BoolValue;
	g_DetectJitter = g_CvarDetectJitter.BoolValue;
	g_DetectAimLock = g_CvarDetectAimLock.BoolValue;
	g_DetectAutoShoot = g_CvarDetectAutoShoot.BoolValue;
	g_DetectInterpExploit = g_CvarDetectInterpExploit.BoolValue;
	g_DetectTrigger = g_CvarDetectTrigger.BoolValue;
	g_DetectBhopMacro = g_CvarDetectBhopMacro.BoolValue;
	g_DetectFastDuck = g_CvarDetectFastDuck.BoolValue;
	g_DetectUserCmdReuse = g_CvarDetectUserCmdReuse.BoolValue;
	g_DetectAttackTickRewind = g_CvarDetectAttackTickRewind.BoolValue;
	g_DetectMicroMoveAntiAim = g_CvarDetectMicroMoveAntiAim.BoolValue;
	g_DetectCommandRate = g_CvarDetectCommandRate.BoolValue;
	g_DetectClientCvars = g_CvarDetectClientCvars.BoolValue;
	g_ForensicsGloballyEnabled = g_CvarForensicsEnable.BoolValue;
	if (!g_ForensicsGloballyEnabled)
	{
		RemoveAllForensicGlows();
	}

	bool previousCombatSurf = g_CombatSurfActive;
	g_CombatSurfActive = ResolveCombatSurfMode();
	g_TargetTraceNeeded = g_DetectAimSnap
		|| g_DetectAimLock
		|| g_DetectAutoShoot
		|| g_DetectTrigger;
	RefreshDebugHudTimer();
	RefreshInterpAuditTimer();
	RefreshClientCvarAuditTimer();

	if (previousCombatSurf != g_CombatSurfActive)
	{
		DebugLog(DEBUG_LEVEL_DETECTIONS, "Combat surf protections %s.", g_CombatSurfActive ? "enabled" : "disabled");
	}

	EnsureGotvName();
}

bool ResolveCombatSurfMode()
{
	char ruleset[32];
	g_CvarRuleset.GetString(ruleset, sizeof(ruleset));

	if (StrEqual(ruleset, "combat_surf", false) || StrEqual(ruleset, "combat-surf", false) || StrEqual(ruleset, "surf", false))
	{
		return true;
	}

	if (StrEqual(ruleset, "normal", false))
	{
		return false;
	}

	char mapName[PLATFORM_MAX_PATH];
	GetCurrentMap(mapName, sizeof(mapName));

	char prefix[32];
	g_CvarSurfPrefix.GetString(prefix, sizeof(prefix));
	if (prefix[0] != '\0' && StrContains(mapName, prefix, false) == 0)
	{
		return true;
	}

	return g_CvarSvAirAccelerate != null && g_CvarSvAirAccelerate.FloatValue >= g_CvarAutoSurfAirAccelerate.FloatValue;
}

void EnsureGotvName()
{
	if (g_CvarTvName == null || !g_CvarRenameGotv.BoolValue)
	{
		return;
	}

	char desiredName[128];
	char currentName[128];
	g_CvarGotvName.GetString(desiredName, sizeof(desiredName));
	g_CvarTvName.GetString(currentName, sizeof(currentName));
	if (desiredName[0] == '\0' || StrEqual(desiredName, currentName, false))
	{
		return;
	}

	g_IsSettingTvName = true;
	g_CvarTvName.SetString(desiredName);
	g_IsSettingTvName = false;
	DebugLog(DEBUG_LEVEL_VERBOSE, "Set tv_name to \"%s\".", desiredName);
}

void RunInvalidAngleChecks(int client, const float angles[3], float now)
{
	if (!g_DetectInvalidAngles)
	{
		return;
	}

	if (angles[0] < -91.0 || angles[0] > 91.0 || FloatAbs(angles[2]) > g_CvarMaxRoll.FloatValue)
	{
		if ((now - g_LastInvalidAnglesTime[client]) < 0.50)
		{
			return;
		}

		char detail[192];
		Format(detail, sizeof(detail), "Impossible eye angles pitch=%.2f yaw=%.2f roll=%.2f.", angles[0], angles[1], angles[2]);
		AddSuspicion(client, g_CvarInvalidAngleScore.FloatValue, "invalid_angles", detail);
		g_LastInvalidAnglesTime[client] = now;
	}
}

void RunFastDuckChecks(int client, int buttons, float now)
{
	if (!g_DetectFastDuck)
	{
		g_FastDuckChain[client] = 0;
		return;
	}

	if ((buttons & IN_BULLRUSH) == 0)
	{
		if (g_FastDuckChain[client] > 0
			&& (now - g_LastFastDuckSampleTime[client]) > g_CvarFastDuckChainWindow.FloatValue)
		{
			g_FastDuckChain[client] = 0;
		}
		return;
	}

	g_FastDuckChain[client] = AdvanceTimedChain(
		g_FastDuckChain[client],
		g_LastFastDuckSampleTime[client],
		now,
		g_CvarFastDuckChainWindow.FloatValue);
	g_LastFastDuckSampleTime[client] = now;
	if (g_FastDuckChain[client] < g_CvarFastDuckChainCount.IntValue)
	{
		return;
	}
	g_FastDuckChain[client] = 0;

	if (g_LastFastDuckTime[client] > 0.0
		&& (now - g_LastFastDuckTime[client]) < g_CvarFastDuckCooldown.FloatValue)
	{
		return;
	}

	g_LastFastDuckTime[client] = now;
	char detail[160];
	Format(detail, sizeof(detail), "Repeated client-sent fast-duck command flag (buttons=0x%x).", buttons);
	AddSuspicion(client, g_CvarFastDuckScore.FloatValue, "fast_duck", detail);
}

void RunUserCmdReuseChecks(int client, int cmdnum, int tickcount, float now)
{
	if (!g_DetectUserCmdReuse)
	{
		return;
	}

	float sampleGap = g_LastUserCmdSampleTime[client] > 0.0 ? now - g_LastUserCmdSampleTime[client] : 0.0;
	if (cmdnum <= 0 || tickcount <= 0 || g_LastUserCmdSampleTime[client] <= 0.0 || sampleGap < 0.0 || sampleGap > 1.0)
	{
		g_HighestUserCmdNumber[client] = cmdnum > 0 ? cmdnum : 0;
		g_UserCmdReuseChain[client] = 0;
		g_LastUserCmdSampleTime[client] = now;
		return;
	}

	int previousHigh = g_HighestUserCmdNumber[client];
	if (previousHigh > 0 && cmdnum < previousHigh)
	{
		g_UserCmdReuseChain[client] = AdvanceTimedChain(
			g_UserCmdReuseChain[client],
			g_LastUserCmdReuseTime[client],
			now,
			g_CvarUserCmdReuseChainWindow.FloatValue);
		g_LastUserCmdReuseTime[client] = now;

		DebugLog(DEBUG_LEVEL_VERBOSE, "%N backward usercmd candidate cmd=%d high=%d tick=%d server_tick=%d chain=%d",
			client,
			cmdnum,
			previousHigh,
			tickcount,
			GetGameTickCount(),
			g_UserCmdReuseChain[client]);

		if (g_UserCmdReuseChain[client] >= g_CvarUserCmdReuseChainCount.IntValue)
		{
			char detail[192];
			Format(detail, sizeof(detail), "Repeated backward user-command reuse cmd=%d previous_high=%d tick=%d server_tick=%d.",
				cmdnum,
				previousHigh,
				tickcount,
				GetGameTickCount());
			AddSuspicion(client, g_CvarUserCmdReuseScore.FloatValue, "usercmd_reuse", detail);
			g_UserCmdReuseChain[client] = 0;
			g_HighestUserCmdNumber[client] = cmdnum;
		}
	}
	else if (cmdnum > previousHigh)
	{
		g_HighestUserCmdNumber[client] = cmdnum;
	}

	g_LastUserCmdSampleTime[client] = now;
}

void RunAttackTickRewindChecks(int client, bool attackJustPressed, int cmdnum, int tickcount, float now)
{
	if (!g_DetectAttackTickRewind || !attackJustPressed)
	{
		return;
	}

	float sampleGap = g_LastRunCmdTime[client] > 0.0 ? now - g_LastRunCmdTime[client] : 0.0;
	if (cmdnum <= 0 || tickcount <= 0
		|| g_LastRunCmdNumber[client] <= 0 || g_LastRunCmdTickCount[client] <= 0
		|| cmdnum != g_LastRunCmdNumber[client] + 1
		|| sampleGap < 0.0 || sampleGap > 0.25)
	{
		return;
	}

	float tickInterval = g_ServerTickInterval;
	if (tickInterval <= 0.0)
	{
		return;
	}

	int minimumRewindTicks = RoundToCeil((g_CvarAttackTickRewindMinMs.FloatValue / 1000.0) / tickInterval);
	if (minimumRewindTicks < 2)
	{
		minimumRewindTicks = 2;
	}

	int rewindTicks = g_LastRunCmdTickCount[client] - tickcount;
	if (rewindTicks < minimumRewindTicks)
	{
		if (g_AttackTickRewindChain[client] > 0
			&& (now - g_LastAttackTickRewindTime[client]) > g_CvarAttackTickRewindChainWindow.FloatValue)
		{
			g_AttackTickRewindChain[client] = 0;
		}
		return;
	}

	g_AttackTickRewindChain[client] = AdvanceTimedChain(
		g_AttackTickRewindChain[client],
		g_LastAttackTickRewindTime[client],
		now,
		g_CvarAttackTickRewindChainWindow.FloatValue);
	g_LastAttackTickRewindTime[client] = now;

	float rewindMs = float(rewindTicks) * tickInterval * 1000.0;
	DebugLog(DEBUG_LEVEL_VERBOSE, "%N attack tick-rewind candidate cmd=%d tick=%d previous=%d rewind=%.1fms chain=%d",
		client,
		cmdnum,
		tickcount,
		g_LastRunCmdTickCount[client],
		rewindMs,
		g_AttackTickRewindChain[client]);

	if (g_AttackTickRewindChain[client] < g_CvarAttackTickRewindChainCount.IntValue)
	{
		return;
	}

	g_AttackTickRewindChain[client] = 0;
	if (g_LastAttackTickRewindDetectionTime[client] > 0.0
		&& (now - g_LastAttackTickRewindDetectionTime[client]) < g_CvarAttackTickRewindCooldown.FloatValue)
	{
		return;
	}

	g_LastAttackTickRewindDetectionTime[client] = now;
	char detail[192];
	Format(detail, sizeof(detail), "Repeated shot command rewound tick_count by %.1fms (%d ticks at %.1fHz).",
		rewindMs,
		rewindTicks,
		1.0 / tickInterval);
	AddSuspicion(client, g_CvarAttackTickRewindScore.FloatValue, "attack_tick_rewind", detail);
}

void ResetMicroMoveWindow(int client)
{
	g_MicroMoveWindowStart[client] = 0.0;
	g_LastMicroMoveSampleTime[client] = 0.0;
	g_MicroMoveSamples[client] = 0;
	g_LastMicroMoveDirection[client] = 0;
}

void RunMicroMoveAntiAimChecks(int client, int buttons, const float vel[3], bool onGround, float now)
{
	if (!g_DetectMicroMoveAntiAim || !onGround || (buttons & (IN_ATTACK | IN_ATTACK2)) != 0)
	{
		ResetMicroMoveWindow(client);
		return;
	}

	float forwardMagnitude = FloatAbs(vel[0]);
	bool exactLegacyMicroMove = FloatAbs(forwardMagnitude - 1.01) <= 0.08
		|| FloatAbs(forwardMagnitude - 2.97) <= 0.12;
	if (!exactLegacyMicroMove || FloatAbs(vel[1]) > 0.05 || FloatAbs(vel[2]) > 0.05
		|| GetHorizontalSpeed(client) >= 25.0)
	{
		ResetMicroMoveWindow(client);
		return;
	}

	int direction = vel[0] >= 0.0 ? 1 : -1;
	float tickInterval = g_ServerTickInterval;
	float maximumSampleGap = tickInterval > 0.0 ? tickInterval * 3.5 : 0.05;
	if (maximumSampleGap < 0.05)
	{
		maximumSampleGap = 0.05;
	}

	if (g_MicroMoveWindowStart[client] <= 0.0
		|| now < g_MicroMoveWindowStart[client]
		|| (now - g_LastMicroMoveSampleTime[client]) > maximumSampleGap
		|| g_LastMicroMoveDirection[client] == direction)
	{
		g_MicroMoveWindowStart[client] = now;
		g_MicroMoveSamples[client] = 1;
		g_LastMicroMoveDirection[client] = direction;
		g_LastMicroMoveSampleTime[client] = now;
		return;
	}

	g_MicroMoveSamples[client]++;
	g_LastMicroMoveDirection[client] = direction;
	g_LastMicroMoveSampleTime[client] = now;

	float elapsed = now - g_MicroMoveWindowStart[client];
	if (elapsed < g_CvarMicroMoveWindow.FloatValue
		|| g_MicroMoveSamples[client] < g_CvarMicroMoveMinSamples.IntValue)
	{
		return;
	}

	int samples = g_MicroMoveSamples[client];
	ResetMicroMoveWindow(client);
	if (g_LastMicroMoveDetectionTime[client] > 0.0
		&& (now - g_LastMicroMoveDetectionTime[client]) < g_CvarMicroMoveCooldown.FloatValue)
	{
		return;
	}

	g_LastMicroMoveDetectionTime[client] = now;
	char detail[192];
	Format(detail, sizeof(detail), "Repeated exact anti-aim micro-movement pattern (%d alternating samples over %.2fs).",
		samples,
		elapsed);
	AddSuspicion(client, g_CvarMicroMoveScore.FloatValue, "micromove_aa", detail);
}

void RunCommandRateChecks(int client, float now)
{
	if (!g_DetectCommandRate)
	{
		return;
	}

	float tickInterval = g_ServerTickInterval;
	if (tickInterval <= 0.0)
	{
		return;
	}

	float engineNow = GetEngineTime();
	float maxBudget = g_CvarCommandRateBurstSeconds.FloatValue / tickInterval;
	if (g_CommandRateBudgetTime[client] <= 0.0 || engineNow < g_CommandRateBudgetTime[client])
	{
		g_CommandRateBudget[client] = maxBudget - 1.0;
		g_CommandRateBudgetTime[client] = engineNow;
		g_LastCommandRateLatency[client] = GetClientLatency(client, NetFlow_Outgoing);
		return;
	}

	float elapsed = engineNow - g_CommandRateBudgetTime[client];
	g_CommandRateBudget[client] += (elapsed / tickInterval) * COMMAND_RATE_REFILL_GRACE;
	if (g_CommandRateBudget[client] > maxBudget)
	{
		g_CommandRateBudget[client] = maxBudget;
	}
	g_CommandRateBudget[client] -= 1.0;
	g_CommandRateBudgetTime[client] = engineNow;

	if (g_CommandRateBudget[client] >= 0.0)
	{
		if (g_CommandRateChain[client] > 0
			&& (now - g_LastCommandRateEventTime[client]) > g_CvarCommandRateChainWindow.FloatValue)
		{
			g_CommandRateChain[client] = 0;
		}
		return;
	}

	float latency = GetClientLatency(client, NetFlow_Outgoing);
	if (g_LastCommandRateLatency[client] > 0.0
		&& FloatAbs(latency - g_LastCommandRateLatency[client]) > g_CvarCommandRateLatencyTolerance.FloatValue)
	{
		g_CommandRateBudget[client] = maxBudget;
		g_CommandRateChain[client] = 0;
		g_LastCommandRateLatency[client] = latency;
		return;
	}
	g_LastCommandRateLatency[client] = latency;

	g_CommandRateChain[client] = AdvanceTimedChain(
		g_CommandRateChain[client],
		g_LastCommandRateEventTime[client],
		now,
		g_CvarCommandRateChainWindow.FloatValue);
	g_LastCommandRateEventTime[client] = now;

	if (g_CommandRateChain[client] == 1 || (g_CommandRateChain[client] % 10) == 0)
	{
		DebugLog(DEBUG_LEVEL_VERBOSE, "%N command-rate candidate credit=%.1f latency=%.3f chain=%d",
			client,
			g_CommandRateBudget[client],
			latency,
			g_CommandRateChain[client]);
	}

	if (g_CommandRateChain[client] < g_CvarCommandRateChainCount.IntValue)
	{
		return;
	}

	g_CommandRateChain[client] = 0;
	g_CommandRateBudget[client] = maxBudget * 0.5;
	if (g_LastCommandRateDetectionTime[client] > 0.0
		&& (now - g_LastCommandRateDetectionTime[client]) < g_CvarCommandRateCooldown.FloatValue)
	{
		return;
	}

	g_LastCommandRateDetectionTime[client] = now;
	char detail[192];
	Format(detail, sizeof(detail), "Sustained command throughput exhausted %.1fs of server-tick credit at %.0fHz (latency %.1fms).",
		g_CvarCommandRateBurstSeconds.FloatValue,
		1.0 / tickInterval,
		latency * 1000.0);
	AddSuspicion(client, g_CvarCommandRateScore.FloatValue, "command_rate", detail);
}

void RunAimSnapChecks(int client, const float angles[3], int target, float targetDistance, float now)
{
	if (!g_DetectAimSnap || !g_HasLastAngles[client] || target <= 0)
	{
		return;
	}

	if (target == g_CurrentCrosshairTarget[client] || targetDistance < g_CvarAimSnapMinDistance.FloatValue)
	{
		return;
	}

	float delta = GetAngleDelta(g_LastAngles[client], angles);
	if (delta < g_CvarAimSnapAngle.FloatValue)
	{
		return;
	}

	g_SnapChain[client] = AdvanceTimedChain(g_SnapChain[client], g_LastSnapEventTime[client], now, g_CvarAimSnapChainWindow.FloatValue);
	g_LastSnapEventTime[client] = now;

	DebugLog(DEBUG_LEVEL_VERBOSE, "%N aim-snap candidate target=%N delta=%.2f distance=%.1f chain=%d",
		client,
		target,
		delta,
		targetDistance,
		g_SnapChain[client]);

	if (g_SnapChain[client] >= g_CvarAimSnapChainCount.IntValue)
	{
		char detail[192];
		Format(detail, sizeof(detail), "Repeated %.1f degree snap onto %N at %.0f units.",
			delta,
			target,
			targetDistance);

		AddSuspicion(client, g_CvarAimSnapScore.FloatValue, "aim_snap", detail);
		g_SnapChain[client] = 0;
	}
}

void RunSpinbotChecks(int client, const float angles[3], float now)
{
	if (!g_DetectSpinbot || !g_HasLastAngles[client])
	{
		g_SpinWindowStart[client] = 0.0;
		g_SpinAccumYaw[client] = 0.0;
		g_SpinAccumPitch[client] = 0.0;
		g_SpinSampleCount[client] = 0;

		if (!g_DetectSpinbot)
		{
			g_SpinChain[client] = 0;
			g_LastSpinEventTime[client] = 0.0;
		}

		return;
	}

	float yawDelta = FloatAbs(NormalizeAngle(angles[1] - g_LastAngles[client][1]));
	float pitchDelta = FloatAbs(NormalizeAngle(angles[0] - g_LastAngles[client][0]));

	if (g_SpinWindowStart[client] <= 0.0 || now < g_SpinWindowStart[client])
	{
		g_SpinWindowStart[client] = now;
		g_SpinAccumYaw[client] = 0.0;
		g_SpinAccumPitch[client] = 0.0;
		g_SpinSampleCount[client] = 0;
	}

	g_SpinAccumYaw[client] += yawDelta;
	g_SpinAccumPitch[client] += pitchDelta;
	g_SpinSampleCount[client]++;

	float elapsed = now - g_SpinWindowStart[client];
	if (elapsed < g_CvarSpinbotMinWindow.FloatValue)
	{
		return;
	}

	float yawRate = g_SpinAccumYaw[client] / elapsed;
	float pitchRatio = (g_SpinAccumPitch[client] <= 1.0) ? g_SpinAccumYaw[client] : (g_SpinAccumYaw[client] / g_SpinAccumPitch[client]);

	if (g_SpinSampleCount[client] >= 8
		&& yawRate >= g_CvarSpinbotMinYawRate.FloatValue
		&& pitchRatio >= g_CvarSpinbotYawPitchRatio.FloatValue)
	{
		g_SpinChain[client] = AdvanceTimedChain(g_SpinChain[client], g_LastSpinEventTime[client], now, g_CvarSpinbotChainWindow.FloatValue);
		g_LastSpinEventTime[client] = now;

		DebugLog(DEBUG_LEVEL_VERBOSE, "%N spinbot candidate yaw_rate=%.1f yaw=%.1f pitch=%.1f ratio=%.2f chain=%d",
			client,
			yawRate,
			g_SpinAccumYaw[client],
			g_SpinAccumPitch[client],
			pitchRatio,
			g_SpinChain[client]);

		if (g_SpinChain[client] >= g_CvarSpinbotChainCount.IntValue)
		{
			char detail[192];
			Format(detail, sizeof(detail), "Sustained spin-like yaw rate %.0f deg/s over %.2fs (yaw %.0f, pitch %.0f).",
				yawRate,
				elapsed,
				g_SpinAccumYaw[client],
				g_SpinAccumPitch[client]);

			AddSuspicion(client, g_CvarSpinbotScore.FloatValue, "spinbot", detail);
			g_SpinChain[client] = 0;
		}
	}

	g_SpinWindowStart[client] = now;
	g_SpinAccumYaw[client] = 0.0;
	g_SpinAccumPitch[client] = 0.0;
	g_SpinSampleCount[client] = 0;
}

void RunJitterChecks(int client, int buttons, const float angles[3], float now)
{
	if (!g_DetectJitter || !g_HasLastAngles[client])
	{
		g_LastYawDirection[client] = 0;

		if (!g_DetectJitter)
		{
			g_JitterChain[client] = 0;
			g_LastJitterEventTime[client] = 0.0;
		}

		return;
	}

	if ((buttons & IN_ATTACK) != 0 || (now - g_LastShotTime[client]) <= g_CvarAimLockRecentShotWindow.FloatValue)
	{
		g_LastYawDirection[client] = 0;
		return;
	}

	float yawDeltaRaw = NormalizeAngle(angles[1] - g_LastAngles[client][1]);
	float yawDelta = FloatAbs(yawDeltaRaw);
	float pitchDelta = FloatAbs(NormalizeAngle(angles[0] - g_LastAngles[client][0]));
	if (yawDelta < g_CvarJitterMinYaw.FloatValue || pitchDelta > g_CvarJitterMaxPitch.FloatValue)
	{
		g_LastYawDirection[client] = 0;
		return;
	}

	int yawDirection = (yawDeltaRaw >= 0.0) ? 1 : -1;
	if (g_LastYawDirection[client] != 0 && yawDirection != g_LastYawDirection[client])
	{
		g_JitterChain[client] = AdvanceTimedChain(g_JitterChain[client], g_LastJitterEventTime[client], now, g_CvarJitterChainWindow.FloatValue);
		g_LastJitterEventTime[client] = now;

		DebugLog(DEBUG_LEVEL_VERBOSE, "%N jitter candidate yaw=%.1f pitch=%.1f chain=%d",
			client,
			yawDelta,
			pitchDelta,
			g_JitterChain[client]);

		if (g_JitterChain[client] >= g_CvarJitterChainCount.IntValue)
		{
			char detail[192];
			Format(detail, sizeof(detail), "Repeated anti-aim jitter with %.1f degree yaw flips and %.1f degree pitch movement.",
				yawDelta,
				pitchDelta);

			AddSuspicion(client, g_CvarJitterScore.FloatValue, "jitter_aa", detail);
			g_JitterChain[client] = 0;
		}
	}

	g_LastYawDirection[client] = yawDirection;
}

void ResetAimLockWindow(int client)
{
	g_AimLockWindowStart[client] = 0.0;
	g_AimLockAccumError[client] = 0.0;
	g_AimLockTargetTravel[client] = 0.0;
	g_LastAimLockTargetPos[client][0] = 0.0;
	g_LastAimLockTargetPos[client][1] = 0.0;
	g_LastAimLockTargetPos[client][2] = 0.0;
	g_AimLockTrackedTarget[client] = 0;
	g_AimLockSampleCount[client] = 0;
}

void RunAimLockChecks(int client, int buttons, const float angles[3], int target, float targetDistance, float now)
{
	if (!g_DetectAimLock)
	{
		g_AimLockChain[client] = 0;
		g_LastAimLockEventTime[client] = 0.0;
		ResetAimLockWindow(client);
		return;
	}

	bool isTrackingHostile = target > 0;
	bool isActivelyFiring = ((buttons & IN_ATTACK) != 0) || ((now - g_LastShotTime[client]) <= g_CvarAimLockRecentShotWindow.FloatValue);
	if (!isTrackingHostile || !isActivelyFiring || targetDistance < g_CvarAimLockMinDistance.FloatValue)
	{
		ResetAimLockWindow(client);
		return;
	}

	float targetVelocity[3];
	GetEntPropVector(target, Prop_Data, "m_vecAbsVelocity", targetVelocity);
	targetVelocity[2] = 0.0;
	if (GetVectorLength(targetVelocity) < g_CvarAimLockMinTargetSpeed.FloatValue)
	{
		ResetAimLockWindow(client);
		return;
	}

	float targetEyePosition[3];
	GetClientEyePosition(target, targetEyePosition);

	if (g_AimLockTrackedTarget[client] != target || g_AimLockWindowStart[client] <= 0.0 || now < g_AimLockWindowStart[client])
	{
		g_AimLockWindowStart[client] = now;
		g_AimLockAccumError[client] = 0.0;
		g_AimLockTargetTravel[client] = 0.0;
		g_LastAimLockTargetPos[client][0] = targetEyePosition[0];
		g_LastAimLockTargetPos[client][1] = targetEyePosition[1];
		g_LastAimLockTargetPos[client][2] = targetEyePosition[2];
		g_AimLockTrackedTarget[client] = target;
		g_AimLockSampleCount[client] = 0;
	}

	float aimError = GetAimErrorToTarget(client, angles, targetEyePosition);
	if (g_AimLockSampleCount[client] > 0)
	{
		g_AimLockTargetTravel[client] += GetVectorDistance(targetEyePosition, g_LastAimLockTargetPos[client]);
	}

	g_LastAimLockTargetPos[client][0] = targetEyePosition[0];
	g_LastAimLockTargetPos[client][1] = targetEyePosition[1];
	g_LastAimLockTargetPos[client][2] = targetEyePosition[2];
	g_AimLockAccumError[client] += aimError;
	g_AimLockSampleCount[client]++;

	float elapsed = now - g_AimLockWindowStart[client];
	if (elapsed < g_CvarAimLockWindow.FloatValue)
	{
		return;
	}

	float averageError = g_AimLockAccumError[client] / float(g_AimLockSampleCount[client]);
	if (g_AimLockSampleCount[client] >= 8
		&& averageError <= g_CvarAimLockMaxError.FloatValue
		&& g_AimLockTargetTravel[client] >= g_CvarAimLockMinTargetTravel.FloatValue)
	{
		g_AimLockChain[client] = AdvanceTimedChain(g_AimLockChain[client], g_LastAimLockEventTime[client], now, g_CvarAimLockChainWindow.FloatValue);
		g_LastAimLockEventTime[client] = now;

		DebugLog(DEBUG_LEVEL_VERBOSE, "%N aimlock candidate target=%N error=%.2f travel=%.1f chain=%d",
			client,
			target,
			averageError,
			g_AimLockTargetTravel[client],
			g_AimLockChain[client]);

		if (g_AimLockChain[client] >= g_CvarAimLockChainCount.IntValue)
		{
			char detail[192];
			Format(detail, sizeof(detail), "Tracked %N at %.2f average error while the target moved %.0f units over %.2fs.",
				target,
				averageError,
				g_AimLockTargetTravel[client],
				elapsed);

			AddSuspicion(client, g_CvarAimLockScore.FloatValue, "aim_lock", detail);
			g_AimLockChain[client] = 0;
		}
	}

	ResetAimLockWindow(client);
}

void TrackAttackPress(int client, bool attackJustPressed, int target, float targetDistance, float now, int cmdnum)
{
	if (g_PendingAutoShoot[client] && (now - g_LastAttackPressTime[client]) > 0.25)
	{
		g_PendingAutoShoot[client] = false;
	}

	if (!attackJustPressed)
	{
		return;
	}

	g_LastAttackPressTime[client] = now;
	g_LastAttackPressCmd[client] = cmdnum;
	g_LastAttackPressTarget[client] = target;
	g_LastAttackPressDistance[client] = targetDistance;
	g_PendingAutoShoot[client] = target > 0;
}

void RunAutoShootChecks(int client, float now)
{
	if (!g_PendingAutoShoot[client])
	{
		return;
	}

	g_PendingAutoShoot[client] = false;

	if (!g_DetectAutoShoot || !g_TargetAcquireReliable[client]
		|| !IsHostileTarget(client, g_LastAttackPressTarget[client]))
	{
		return;
	}

	if (g_LastAttackPressDistance[client] < g_CvarAutoShootMinDistance.FloatValue)
	{
		return;
	}

	int cmdGap = g_LastAttackPressCmd[client] - g_TargetAcquireCmd[client];
	if (cmdGap < 0 || cmdGap > g_CvarAutoShootMaxCmdGap.IntValue)
	{
		return;
	}

	g_AutoShootChain[client] = AdvanceTimedChain(g_AutoShootChain[client], g_LastAutoShootEventTime[client], now, g_CvarAutoShootChainWindow.FloatValue);
	g_LastAutoShootEventTime[client] = now;

	DebugLog(DEBUG_LEVEL_VERBOSE, "%N autoshoot candidate target=%N cmd_gap=%d distance=%.1f chain=%d",
		client,
		g_LastAttackPressTarget[client],
		cmdGap,
		g_LastAttackPressDistance[client],
		g_AutoShootChain[client]);

	if (g_AutoShootChain[client] >= g_CvarAutoShootChainCount.IntValue)
	{
		char detail[192];
		Format(detail, sizeof(detail), "Repeated %d-command autoshoot onto %N at %.0f units.",
			cmdGap,
			g_LastAttackPressTarget[client],
			g_LastAttackPressDistance[client]);

		AddSuspicion(client, g_CvarAutoShootScore.FloatValue, "autoshoot", detail);
		g_AutoShootChain[client] = 0;
	}
}

void RunBhopChecks(int client, bool jumpJustPressed, bool onGround, float now)
{
	if (!g_DetectBhopMacro || g_CombatSurfActive)
	{
		g_BhopPerfectStreak[client] = 0;
		return;
	}

	if (!jumpJustPressed || !onGround)
	{
		return;
	}

	if (!ShouldCheckBhopMacros(client))
	{
		g_BhopPerfectStreak[client] = 0;
		return;
	}

	float airTime = g_LastGroundTouchTime[client] - g_LastAirStartTime[client];
	if (g_LastAirStartTime[client] <= 0.0 || airTime < g_CvarBhopMinAirTime.FloatValue)
	{
		g_BhopPerfectStreak[client] = 0;
		return;
	}

	float elapsed = now - g_LastGroundTouchTime[client];
	if (elapsed < 0.0 || elapsed > g_CvarBhopPerfectWindow.FloatValue)
	{
		g_BhopPerfectStreak[client] = 0;
		return;
	}

	g_BhopPerfectStreak[client]++;

	DebugLog(DEBUG_LEVEL_VERBOSE, "%N bhop candidate landing=%.4f air=%.3f streak=%d",
		client,
		elapsed,
		airTime,
		g_BhopPerfectStreak[client]);

	if (g_BhopPerfectStreak[client] >= g_CvarBhopChainCount.IntValue)
	{
		char detail[160];
		Format(detail, sizeof(detail), "Completed %d perfect bhops within %.1fms of landing after %.2fs airborne.",
			g_BhopPerfectStreak[client],
			elapsed * 1000.0,
			airTime);

		AddSuspicion(client, g_CvarBhopScore.FloatValue, "bhop_macro", detail);
		g_BhopPerfectStreak[client] = 0;
	}
}

bool ShouldTraceTarget(int client, bool attackJustPressed, const float angles[3], float now)
{
	if (!g_TargetTraceNeeded)
	{
		return false;
	}

	if (g_LastTargetTraceTime[client] <= 0.0 || now < g_LastTargetTraceTime[client])
	{
		return true;
	}

	if (attackJustPressed)
	{
		return true;
	}

	if (g_DetectAimSnap && g_HasLastAngles[client]
		&& GetAngleDelta(g_LastAngles[client], angles) >= (g_CvarAimSnapAngle.FloatValue * 0.5))
	{
		return true;
	}

	float interval = g_CvarTargetTraceInterval.FloatValue;
	return interval <= 0.0 || (now - g_LastTargetTraceTime[client]) >= interval;
}

void UpdateTargetTracking(int client, int target, float targetDistance, float now, int cmdnum, bool acquisitionReliable)
{
	if (target > 0 && target != g_CurrentCrosshairTarget[client])
	{
		g_TargetAcquireTime[client] = now;
		g_TargetAcquireDistance[client] = targetDistance;
		g_TargetAcquireCmd[client] = cmdnum;
		g_TargetAcquireReliable[client] = acquisitionReliable;
	}
	else if (target <= 0)
	{
		g_TargetAcquireTime[client] = 0.0;
		g_TargetAcquireDistance[client] = 0.0;
		g_TargetAcquireCmd[client] = 0;
		g_TargetAcquireReliable[client] = false;
	}

	g_CurrentCrosshairTarget[client] = target;
	g_CurrentCrosshairDistance[client] = targetDistance;
}

void StoreRunCmdState(int client, int buttons, const float angles[3], bool onGround, int cmdnum, int tickcount, float now)
{
	g_LastButtons[client] = buttons;
	g_LastAngles[client][0] = angles[0];
	g_LastAngles[client][1] = angles[1];
	g_LastAngles[client][2] = angles[2];
	g_HasLastAngles[client] = true;
	g_WasOnGround[client] = onGround;
	g_LastRunCmdNumber[client] = cmdnum;
	g_LastRunCmdTickCount[client] = tickcount;
	g_LastRunCmdTime[client] = now;
}

int GetCrosshairTarget(int client, const float eyeAngles[3], float &targetDistance)
{
	targetDistance = 0.0;

	float eyePosition[3];
	GetClientEyePosition(client, eyePosition);

	TR_TraceRayFilter(eyePosition, eyeAngles, MASK_SHOT, RayType_Infinite, TraceFilter_IgnoreSelf, client);
	int target = -1;
	if (TR_DidHit())
	{
		int entity = TR_GetEntityIndex();
		if (entity >= 1 && entity <= MaxClients && IsHostileTarget(client, entity))
		{
			float endPosition[3];
			TR_GetEndPosition(endPosition);
			targetDistance = GetVectorDistance(eyePosition, endPosition);
			target = entity;
		}
	}

	return target;
}

public bool TraceFilter_IgnoreSelf(int entity, int mask, any data)
{
	return entity != data;
}

bool ShouldCheckBhopMacros(int client)
{
	if (g_CvarSvAutoBunnyHopping != null && g_CvarSvAutoBunnyHopping.BoolValue)
	{
		return false;
	}

	if (g_CvarSvEnableBunnyHopping != null && g_CvarSvEnableBunnyHopping.BoolValue)
	{
		return false;
	}

	float velocity[3];
	GetEntPropVector(client, Prop_Data, "m_vecAbsVelocity", velocity);
	velocity[2] = 0.0;

	return GetVectorLength(velocity) <= g_CvarBhopMaxSpeed.FloatValue;
}

bool IsHostileTarget(int client, int target)
{
	if (!IsTrackedPlayer(client) || !IsTrackedPlayer(target) || !IsPlayerAlive(target) || client == target)
	{
		return false;
	}

	int clientTeam = GetClientTeam(client);
	int targetTeam = GetClientTeam(target);

	if (clientTeam <= CS_TEAM_SPECTATOR || targetTeam <= CS_TEAM_SPECTATOR)
	{
		return false;
	}

	if (clientTeam != targetTeam)
	{
		return true;
	}

	if (g_CvarTeammatesAreEnemies != null && g_CvarTeammatesAreEnemies.BoolValue)
	{
		return true;
	}

	return g_CvarFriendlyFire != null && g_CvarFriendlyFire.BoolValue;
}

float GetAimErrorToTarget(int client, const float angles[3], const float targetPosition[3])
{
	float eyePosition[3];
	GetClientEyePosition(client, eyePosition);

	float toTarget[3];
	MakeVectorFromPoints(eyePosition, targetPosition, toTarget);

	float targetAngles[3];
	GetVectorAngles(toTarget, targetAngles);
	return GetAngleDelta(angles, targetAngles);
}

float GetAngleDelta(const float previous[3], const float current[3])
{
	float pitchDelta = FloatAbs(NormalizeAngle(current[0] - previous[0]));
	float yawDelta = FloatAbs(NormalizeAngle(current[1] - previous[1]));
	return SquareRoot((pitchDelta * pitchDelta) + (yawDelta * yawDelta));
}

float NormalizeAngle(float angle)
{
	while (angle > 180.0)
	{
		angle -= 360.0;
	}

	while (angle < -180.0)
	{
		angle += 360.0;
	}

	return angle;
}

int AdvanceTimedChain(int currentCount, float lastEventTime, float now, float maxGap)
{
	if ((now - lastEventTime) > maxGap)
	{
		return 1;
	}

	return currentCount + 1;
}

void AddSuspicion(int client, float amount, const char[] detector, const char[] detail, bool allowPunishment = true)
{
	if (!IsTrackedPlayer(client))
	{
		return;
	}

	DecaySuspicion(client);
	g_SuspicionScore[client] += amount;
	g_DetectionCount[client]++;
	g_LastDetectionTime[client] = GetGameTime();
	strcopy(g_LastDetector[client], sizeof(g_LastDetector[]), detector);
	strcopy(g_LastDetectionDetail[client], sizeof(g_LastDetectionDetail[]), detail);

	char auth[64];
	if (!GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth), true))
	{
		strcopy(auth, sizeof(auth), "UNKNOWN");
	}

	LogMessage("[Eclipse] detector=%s client=%N auth=%s score=%.1f add=%.1f detail=%s",
		detector,
		client,
		auth,
		g_SuspicionScore[client],
		amount,
		detail);

	DebugLog(DEBUG_LEVEL_DETECTIONS, "%N flagged by %s (+%.1f -> %.1f): %s",
		client,
		detector,
		amount,
		g_SuspicionScore[client],
		detail);

	NotifyDebugWatchers(client, detector, detail, amount);
	NotifyAdmins(client, detector, detail);
	if (allowPunishment)
	{
		EvaluatePunishment(client, detector);
	}
}

void NotifyDebugWatchers(int client, const char[] detector, const char[] detail, float amount)
{
	int userId = GetClientUserId(client);
	for (int admin = 1; admin <= MaxClients; admin++)
	{
		if (!IsClientInGame(admin) || IsFakeClient(admin))
		{
			continue;
		}

		if (!CheckCommandAccess(admin, "sm_eclipse_status", ADMFLAG_GENERIC, true))
		{
			continue;
		}

		bool manuallyWatching = g_DebugWatchUserId[admin] == -1 || g_DebugWatchUserId[admin] == userId;
		bool spectatingTarget = g_CvarDebug.IntValue > 0
			&& g_SpectatorHudEnabled[admin]
			&& GetSpectatedPlayer(admin) == client;
		if (!manuallyWatching && !spectatingTarget)
		{
			continue;
		}

		PrintToChat(admin, "%s %s %N | %s +%.1f = %.1f",
			CHAT_PREFIX,
			spectatingTarget ? "SPEC" : "WATCH",
			client,
			detector,
			amount,
			g_SuspicionScore[client]);
		PrintToConsole(admin, "[Eclipse] %s %N | %s +%.1f = %.1f | %s",
			spectatingTarget ? "SPEC" : "WATCH",
			client,
			detector,
			amount,
			g_SuspicionScore[client],
			detail);
	}
}

void NotifyAdmins(int client, const char[] detector, const char[] detail)
{
	float threshold = g_CvarNotifyThreshold.FloatValue;
	if (threshold <= 0.0 || g_SuspicionScore[client] < threshold)
	{
		return;
	}

	float now = GetGameTime();
	if ((now - g_LastAdminNoticeTime[client]) < 10.0)
	{
		return;
	}

	g_LastAdminNoticeTime[client] = now;

	char message[256];
	Format(message, sizeof(message), "%s %N reached %.1f suspicion via %s. %s",
		CHAT_PREFIX,
		client,
		g_SuspicionScore[client],
		detector,
		detail);

	PrintToServer("%s", message);

	for (int target = 1; target <= MaxClients; target++)
	{
		if (!IsClientInGame(target) || IsFakeClient(target))
		{
			continue;
		}

		if (!CheckCommandAccess(target, "sm_eclipse_notify", ADMFLAG_GENERIC, true))
		{
			continue;
		}

		PrintToChat(target, "%s", message);
	}
}

bool HasSourceBansPP()
{
	return GetFeatureStatus(FeatureType_Native, "SBPP_BanPlayer") == FeatureStatus_Available;
}

void BanThroughSourceBansPP(int client, const char[] reason)
{
	SBPP_BanPlayer(0, client, 0, reason);
}

void EvaluatePunishment(int client, const char[] detector)
{
	if (g_ActionTaken[client] || !IsTrackedPlayer(client))
	{
		return;
	}

	float score = g_SuspicionScore[client];
	float banThreshold = g_CvarBanThreshold.FloatValue;
	if (banThreshold > 0.0 && score >= banThreshold)
	{
		g_ActionTaken[client] = true;

		char reason[192];
		Format(reason, sizeof(reason), "Eclipse: %s (score %.1f)", detector, score);

		if (HasSourceBansPP())
		{
			DebugLog(DEBUG_LEVEL_DETECTIONS, "Banning %N through SourceBans++: %s", client, reason);
			BanThroughSourceBansPP(client, reason);
		}
		else
		{
			DebugLog(DEBUG_LEVEL_DETECTIONS, "Banning %N with fallback BanClient (SourceBans++ not available): %s", client, reason);

			if (!BanClient(client, 0, BANFLAG_AUTO, reason, reason, "Eclipse", 0))
			{
				KickClient(client, "%s", reason);
			}
		}

		return;
	}

	float kickThreshold = g_CvarKickThreshold.FloatValue;
	if (kickThreshold > 0.0 && score >= kickThreshold)
	{
		g_ActionTaken[client] = true;

		char reason[192];
		Format(reason, sizeof(reason), "Eclipse: %s (score %.1f)", detector, score);

		DebugLog(DEBUG_LEVEL_DETECTIONS, "Kicking %N: %s", client, reason);
		KickClient(client, "%s", reason);
	}
}

void DecaySuspicion(int client)
{
	float now = GetGameTime();
	if (g_LastScoreUpdate[client] <= 0.0)
	{
		g_LastScoreUpdate[client] = now;
		return;
	}

	float elapsed = now - g_LastScoreUpdate[client];
	if (elapsed <= 0.0 || g_SuspicionScore[client] <= 0.0)
	{
		g_LastScoreUpdate[client] = now;
		return;
	}

	g_SuspicionScore[client] -= g_CvarScoreDecayPerMinute.FloatValue * (elapsed / 60.0);
	if (g_SuspicionScore[client] < 0.0)
	{
		g_SuspicionScore[client] = 0.0;
	}

	g_LastScoreUpdate[client] = now;
}

void PrintClientStatus(int requester, int target)
{
	if (!IsValidClient(target))
	{
		PrintStatusLine(requester, "Target %d is not in game.", target);
		return;
	}

	DecaySuspicion(target);

	PrintStatusLine(requester,
		"Eclipse %N: score=%.1f detections=%d snap=%d spin=%d jitter=%d lock=%d auto=%d trig=%d",
		target,
		g_SuspicionScore[target],
		g_DetectionCount[target],
		g_SnapChain[target],
		g_SpinChain[target],
		g_JitterChain[target],
		g_AimLockChain[target],
		g_AutoShootChain[target],
		g_TriggerChain[target]);
	PrintStatusLine(requester,
		"Chains: interp=%d bhop=%d cvar=%d usercmd=%d rate=%d fastduck=%d | surf=%d target=%d debug=%d",
		g_InterpChain[target],
		g_BhopPerfectStreak[target],
		g_ClientCvarInvalidChain[target],
		g_UserCmdReuseChain[target],
		g_CommandRateChain[target],
		g_LastFastDuckTime[target] > 0.0,
		g_CombatSurfActive,
		g_CurrentCrosshairTarget[target],
		g_CvarDebug.IntValue);
	PrintStatusLine(requester,
		"Legacy packet chains: attack_tick_rewind=%d/%d micromove_aa=%d/%d | trace_interval=%.3fs server=%.1fHz",
		g_AttackTickRewindChain[target],
		g_CvarAttackTickRewindChainCount.IntValue,
		g_MicroMoveSamples[target],
		g_CvarMicroMoveMinSamples.IntValue,
		g_CvarTargetTraceInterval.FloatValue,
		GetServerTickRate());

	if (g_DetectionCount[target] > 0)
	{
		PrintStatusLine(requester,
			"Last detection: %s (%.1fs ago) - %s",
			g_LastDetector[target],
			GetGameTime() - g_LastDetectionTime[target],
			g_LastDetectionDetail[target]);
	}
}

void PrintStatusLine(int client, const char[] format, any ...)
{
	char buffer[256];
	VFormat(buffer, sizeof(buffer), format, 3);

	if (client > 0)
	{
		ReplyToCommand(client, "%s", buffer);
	}
	else
	{
		PrintToServer("%s", buffer);
	}
}

void DebugLog(int level, const char[] format, any ...)
{
	if (g_CvarDebug == null || g_CvarDebug.IntValue < level)
	{
		return;
	}

	char buffer[256];
	VFormat(buffer, sizeof(buffer), format, 3);

	PrintToServer("[Eclipse] %s", buffer);

	if (g_CvarDebug.IntValue >= DEBUG_LEVEL_VERBOSE)
	{
		for (int client = 1; client <= MaxClients; client++)
		{
			if (!IsClientInGame(client) || IsFakeClient(client))
			{
				continue;
			}

			if (!CheckCommandAccess(client, "sm_eclipse_debug", ADMFLAG_GENERIC, true))
			{
				continue;
			}

			PrintToChat(client, "%s %s", CHAT_PREFIX, buffer);
		}
	}
}

void ResetAllClients(bool clearScore)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		ResetClientState(client, clearScore);
	}
}

void ResetClientState(int client, bool clearScore)
{
	if (client < 1 || client > MaxClients)
	{
		return;
	}

	ResetClientTransientState(client);

	g_LastAdminNoticeTime[client] = 0.0;

	if (!clearScore)
	{
		return;
	}

	g_SuspicionScore[client] = 0.0;
	g_LastScoreUpdate[client] = 0.0;
	g_ActionTaken[client] = false;
	g_LastInterpEventTime[client] = 0.0;
	g_InterpChain[client] = 0;
	g_InterpQueryMask[client] = 0;
	g_ClientInterpolateEnabled[client] = true;
	g_ClientInterpValue[client] = 0.0;
	g_ClientInterpRatioValue[client] = 0.0;
	g_ClientUpdateRateValue[client] = 0.0;
	g_LastInterpAuditRequestTime[client] = 0.0;
	g_LastFastDuckTime[client] = 0.0;
	g_LastAttackTickRewindDetectionTime[client] = 0.0;
	g_LastMicroMoveDetectionTime[client] = 0.0;
	g_LastCommandRateDetectionTime[client] = 0.0;
	g_LastClientCvarInvalidTime[client] = 0.0;
	g_ClientCvarQueryIndex[client] = 0;
	ShuffleClientCvarQueryOrder(client);
	g_ClientCvarInvalidChain[client] = 0;
	g_LastDetector[client][0] = '\0';
	g_LastDetectionDetail[client][0] = '\0';
	g_LastDetectionTime[client] = 0.0;
	g_DetectionCount[client] = 0;
}

void ResetClientTransientState(int client)
{
	g_LastAngles[client][0] = 0.0;
	g_LastAngles[client][1] = 0.0;
	g_LastAngles[client][2] = 0.0;
	g_LastGroundTouchTime[client] = 0.0;
	g_LastAirStartTime[client] = 0.0;
	g_TargetAcquireTime[client] = 0.0;
	g_TargetAcquireDistance[client] = 0.0;
	g_CurrentCrosshairDistance[client] = 0.0;
	g_LastTargetTraceTime[client] = 0.0;
	g_LastSnapEventTime[client] = 0.0;
	g_SpinWindowStart[client] = 0.0;
	g_SpinAccumYaw[client] = 0.0;
	g_SpinAccumPitch[client] = 0.0;
	g_LastSpinEventTime[client] = 0.0;
	g_LastJitterEventTime[client] = 0.0;
	g_LastShotTime[client] = 0.0;
	g_AimLockWindowStart[client] = 0.0;
	g_AimLockAccumError[client] = 0.0;
	g_AimLockTargetTravel[client] = 0.0;
	g_LastAimLockTargetPos[client][0] = 0.0;
	g_LastAimLockTargetPos[client][1] = 0.0;
	g_LastAimLockTargetPos[client][2] = 0.0;
	g_LastAimLockEventTime[client] = 0.0;
	g_LastAutoShootEventTime[client] = 0.0;
	g_LastAttackPressTime[client] = 0.0;
	g_LastAttackPressDistance[client] = 0.0;
	g_LastTriggerEventTime[client] = 0.0;
	g_LastInvalidAnglesTime[client] = 0.0;
	g_LastFastDuckSampleTime[client] = 0.0;
	g_LastUserCmdReuseTime[client] = 0.0;
	g_LastUserCmdSampleTime[client] = 0.0;
	g_LastRunCmdTime[client] = 0.0;
	g_LastAttackTickRewindTime[client] = 0.0;
	g_MicroMoveWindowStart[client] = 0.0;
	g_LastMicroMoveSampleTime[client] = 0.0;
	g_CommandRateBudget[client] = 0.0;
	g_CommandRateBudgetTime[client] = 0.0;
	g_LastCommandRateLatency[client] = 0.0;
	g_LastCommandRateEventTime[client] = 0.0;
	g_LastButtons[client] = 0;
	g_CurrentCrosshairTarget[client] = 0;
	g_TargetAcquireCmd[client] = 0;
	g_SnapChain[client] = 0;
	g_SpinChain[client] = 0;
	g_SpinSampleCount[client] = 0;
	g_JitterChain[client] = 0;
	g_LastYawDirection[client] = 0;
	g_AimLockChain[client] = 0;
	g_AimLockTrackedTarget[client] = 0;
	g_AimLockSampleCount[client] = 0;
	g_LastAttackPressCmd[client] = 0;
	g_LastAttackPressTarget[client] = 0;
	g_AutoShootChain[client] = 0;
	g_TriggerChain[client] = 0;
	g_BhopPerfectStreak[client] = 0;
	g_FastDuckChain[client] = 0;
	g_HighestUserCmdNumber[client] = 0;
	g_UserCmdReuseChain[client] = 0;
	g_LastRunCmdNumber[client] = 0;
	g_LastRunCmdTickCount[client] = 0;
	g_AttackTickRewindChain[client] = 0;
	g_MicroMoveSamples[client] = 0;
	g_LastMicroMoveDirection[client] = 0;
	g_CommandRateChain[client] = 0;
	g_HasLastAngles[client] = false;
	g_WasOnGround[client] = false;
	g_PendingAutoShoot[client] = false;
	g_TargetAcquireReliable[client] = false;
	g_ForensicTraceNext[client] = 0;
	g_LastForensicHurtTime[client] = 0.0;
	g_LastForensicHurtVictim[client] = 0;
	g_LastForensicHurtHitgroup[client] = 0;
	g_LastForensicHurtDamage[client] = 0;
	for (int trace = 0; trace < FORENSIC_TRACE_HISTORY; trace++)
	{
		g_ForensicTraceTime[client][trace] = 0.0;
		g_ForensicTraceHit[client][trace] = false;
		g_ForensicTraceVictim[client][trace] = 0;
		g_ForensicTraceHitgroup[client][trace] = 0;
		g_ForensicTraceDamage[client][trace] = 0;
	}
}

bool IsValidClient(int client)
{
	return client >= 1 && client <= MaxClients && IsClientInGame(client);
}

bool IsTrackedPlayer(int client)
{
	return IsValidClient(client) && !IsFakeClient(client) && !IsClientSourceTV(client) && !IsClientReplay(client);
}


