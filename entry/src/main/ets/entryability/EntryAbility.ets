import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN: number = 0x0000;
const TAG: string = 'SwarmHelmAbility';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;
  private avoidAreaCallback: ((options: window.AvoidAreaOptions) => void) | null = null;

  private applySystemBarStyle(mode: ConfigurationConstant.ColorMode | undefined): void {
    const mainWindow: window.Window | null = this.mainWindow;
    if (mainWindow === null) {
      return;
    }
    const dark: boolean = (mode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) ===
      ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const contentColor: string = dark ? '#E6FFFFFF' : '#E6000000';
    try {
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: contentColor,
        navigationBarContentColor: contentColor,
        enableStatusBarAnimation: true,
        enableNavigationBarAnimation: true
      }).catch(() => {
        // Best-effort immersive bars.
      });
    } catch (_err) {
      // Keep default bars.
    }
  }

  private syncColorMode(mode: ConfigurationConstant.ColorMode | undefined): void {
    const resolved: ConfigurationConstant.ColorMode =
      mode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    AppStorage.setOrCreate<number>('currentColorMode', resolved);
    this.applySystemBarStyle(resolved);
  }

  private refreshAvoidAreas(): void {
    const mainWindow: window.Window | null = this.mainWindow;
    if (mainWindow === null) {
      return;
    }
    try {
      const systemArea: window.AvoidArea =
        mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      let topPx: number = systemArea.topRect.height;
      let bottomPx: number = systemArea.bottomRect.height;
      try {
        const cutoutArea: window.AvoidArea =
          mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
        topPx = Math.max(topPx, cutoutArea.topRect.height);
      } catch (_cutoutErr) {
        // Devices without cutout.
      }
      try {
        const navArea: window.AvoidArea =
          mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
        bottomPx = Math.max(bottomPx, navArea.bottomRect.height);
      } catch (_navErr) {
        // Optional gesture bar.
      }
      AppStorage.setOrCreate<number>('swarmhelmTopInsetPx', topPx);
      AppStorage.setOrCreate<number>('swarmhelmBottomInsetPx', bottomPx);
      try {
        const props: window.WindowProperties = mainWindow.getWindowProperties();
        if (props.windowRect.height > 0) {
          AppStorage.setOrCreate<number>('swarmhelmWindowHeightPx', props.windowRect.height);
        }
      } catch (_propErr) {
        // Page uses fallback height.
      }
    } catch (_err) {
      AppStorage.setOrCreate<number>('swarmhelmTopInsetPx', 0);
      AppStorage.setOrCreate<number>('swarmhelmBottomInsetPx', 0);
    }
  }

  private captureQuickTab(want: Want): void {
    try {
      const tab: Object | undefined = want.parameters?.['quickTab'];
      if (typeof tab === 'string' && tab.length > 0) {
        AppStorage.setOrCreate<string>('pendingQuickTab', tab);
      }
    } catch (_err) {
      // Ignore missing parameter.
    }
  }

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'SwarmHelm onCreate');
    this.syncColorMode(this.context.config.colorMode);
    this.captureQuickTab(want);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.captureQuickTab(want);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.syncColorMode(newConfig.colorMode);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    try {
      const mainWindow: window.Window = windowStage.getMainWindowSync();
      this.mainWindow = mainWindow;
      mainWindow.setWindowLayoutFullScreen(true).then(() => {
        this.refreshAvoidAreas();
      }).catch(() => {
        // Safe padding remains in page.
      });
      this.avoidAreaCallback = (_options: window.AvoidAreaOptions) => {
        this.refreshAvoidAreas();
      };
      mainWindow.on('avoidAreaChange', this.avoidAreaCallback);
      this.refreshAvoidAreas();
      this.syncColorMode(this.context.config.colorMode);
    } catch (_err) {
      // Fallback layout.
    }

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load content: %{public}s', JSON.stringify(err));
        return;
      }
      this.refreshAvoidAreas();
      this.syncColorMode(this.context.config.colorMode);
    });

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (_err) {
      // Default system color mode.
    }
  }

  onWindowStageDestroy(): void {
    if (this.mainWindow !== null && this.avoidAreaCallback !== null) {
      try {
        this.mainWindow.off('avoidAreaChange', this.avoidAreaCallback);
      } catch (_err) {
        // Listener already cleared.
      }
    }
    this.mainWindow = null;
    this.avoidAreaCallback = null;
  }
}
