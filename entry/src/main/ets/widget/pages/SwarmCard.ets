const storage = new LocalStorage();

@Entry(storage)
@Component
struct SwarmCard {
  @LocalStorageProp('runningCount') runningCount: number = 0;
  @LocalStorageProp('pendingCount') pendingCount: number = 0;
  @LocalStorageProp('highRiskCount') highRiskCount: number = 0;
  @LocalStorageProp('endpointLabel') endpointLabel: string = 'Demo · v0.2.11';

  private openTab(tab: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: {
        quickTab: tab
      }
    });
  }

  build() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Image($r('app.media.ic_swarm'))
          .width(16)
          .height(16)
          .fillColor('#FF3B82F6')
        Text($r('app.string.app_title'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#CCFFFFFF')
        Blank()
        if (this.pendingCount > 0) {
          Text(String(this.pendingCount))
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FF111827')
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(9)
            .backgroundColor(this.highRiskCount > 0 ? '#FFF87171' : '#FFF59E0B')
        }
      }
      .width('100%')

      Text(this.endpointLabel)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor('#E6FFFFFF')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(String(this.runningCount))
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FF22D3EE')
            .fontFeature('"tnum" 1')
          Text($r('app.string.widget_running'))
            .fontSize(10)
            .fontColor('#99FFFFFF')
        }
        .alignItems(HorizontalAlign.Start)

        Column({ space: 2 }) {
          Text(String(this.pendingCount))
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFF59E0B')
            .fontFeature('"tnum" 1')
          Text($r('app.string.widget_pending'))
            .fontSize(10)
            .fontColor('#99FFFFFF')
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Blank()

      Row({ space: 8 }) {
        Text($r('app.string.widget_open_inbox'))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFFFF')
          .textAlign(TextAlign.Center)
          .padding({ top: 7, bottom: 7 })
          .borderRadius(12)
          .backgroundColor('#FF0A59F7')
          .layoutWeight(1)
          .onClick(() => {
            this.openTab('approvals');
          })
        Text($r('app.string.widget_open_swarm'))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E6FFFFFF')
          .textAlign(TextAlign.Center)
          .padding({ top: 7, bottom: 7 })
          .borderRadius(12)
          .backgroundColor('#FF2C2C2E')
          .layoutWeight(1)
          .onClick(() => {
            this.openTab('swarm');
          })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .linearGradient({
      angle: 160,
      colors: [['#FF1F2430', 0.0], ['#FF111318', 1.0]]
    })
  }
}
