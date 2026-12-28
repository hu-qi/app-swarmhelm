import { describe, expect, it } from '@ohos/hypium';
import { abilityDelegatorRegistry, Component, Driver, ON } from '@kit.TestKit';
import { Want } from '@kit.AbilityKit';

const delegator: abilityDelegatorRegistry.AbilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();

async function wait(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

export default function abilityTest() {
  describe('SwarmHelmSmokeTest', () => {
    it('walksDemoSwarmApprovalsDispatchAndNodes', 0, async () => {
      const want: Want = {
        bundleName: 'host.huqi.swarmhelm',
        abilityName: 'EntryAbility'
      };
      await delegator.startAbility(want);
      await wait(1600);

      const driver: Driver = Driver.create();

      // 1. Swarm tab loads directly in offline demo mode
      const title: Component = await driver.waitForComponent(ON.id('swarmhelm_page_title'), 6000);
      expect(title !== null).assertTrue();
      const titleText: string = await title.getText();
      expect(titleText.length > 0).assertTrue();

      // 2. Open running task sheet and pause it
      const runCard: Component = await driver.waitForComponent(ON.id('run_card_run_test_flakiness'), 5000);
      await runCard.click();
      await wait(700);
      const pauseBtn: Component = await driver.waitForComponent(ON.id('sheet_run_toggle'), 5000);
      await pauseBtn.click();
      await wait(500);

      // 3. Switch to Approvals inbox, inspect high-risk item, then approve patch_file item
      const inboxTab: Component = await driver.waitForComponent(ON.id('tab_approvals'), 5000);
      await inboxTab.click();
      await wait(700);

      const highFilter: Component = await driver.waitForComponent(ON.id('filter_high'), 5000);
      await highFilter.click();
      await wait(400);

      const approveHigh: Component = await driver.waitForComponent(ON.id('btn_approve_apr_req_901'), 5000);
      await approveHigh.click();
      await wait(700);
      // High-risk approval must require confirmation sheet instead of executing immediately
      const confirmBtn: Component = await driver.waitForComponent(ON.id('sheet_approval_confirm'), 5000);
      expect(confirmBtn !== null).assertTrue();
      const rejectBtn: Component = await driver.waitForComponent(ON.id('sheet_approval_reject'), 5000);
      await rejectBtn.click();
      await wait(500);

      const allFilter: Component = await driver.waitForComponent(ON.id('filter_all'), 5000);
      await allFilter.click();
      await wait(400);
      const approvePatch: Component = await driver.waitForComponent(ON.id('btn_approve_apr_req_902'), 5000);
      await approvePatch.click();
      await wait(500);

      // 4. Switch to Dispatch tab and send a local mock task
      const dispatchTab: Component = await driver.waitForComponent(ON.id('tab_dispatch'), 5000);
      await dispatchTab.click();
      await wait(700);
      const promptInput: Component = await driver.waitForComponent(ON.id('dispatch_prompt_input'), 5000);
      await promptInput.inputText('Check v0.2.11 SSE keepalive');
      await wait(400);
      const sendBtn: Component = await driver.waitForComponent(ON.id('btn_dispatch_send'), 5000);
      await sendBtn.click();
      await wait(700);

      // Verify returned to Swarm tab
      const backTitle: Component = await driver.waitForComponent(ON.id('swarmhelm_page_title'), 5000);
      expect(backTitle !== null).assertTrue();

      // 5. Switch to Nodes tab, toggle theme & language, open About sheet
      const nodesTab: Component = await driver.waitForComponent(ON.id('tab_nodes'), 5000);
      await nodesTab.click();
      await wait(700);
      const darkChip: Component = await driver.waitForComponent(ON.id('theme_dark'), 5000);
      await darkChip.click();
      await wait(450);
      const lightChip: Component = await driver.waitForComponent(ON.id('theme_light'), 5000);
      await lightChip.click();
      await wait(450);
      const sysChip: Component = await driver.waitForComponent(ON.id('theme_system'), 5000);
      await sysChip.click();
      await wait(400);

      const enChip: Component = await driver.waitForComponent(ON.id('locale_en-US'), 5000);
      await enChip.click();
      await wait(500);
      const enTitle: Component = await driver.waitForComponent(ON.id('swarmhelm_page_title'), 5000);
      expect(await enTitle.getText()).assertEqual('Gateways');

      const zhChip: Component = await driver.waitForComponent(ON.id('locale_zh-CN'), 5000);
      await zhChip.click();
      await wait(500);

      // Verify Add Gateway sheet opens with ScanKit QR pairing button
      const addNodeBtn: Component = await driver.waitForComponent(ON.id('btn_add_node'), 5000);
      await addNodeBtn.click();
      await wait(650);
      const scanQrBtn: Component = await driver.waitForComponent(ON.id('btn_scan_qr'), 5000);
      expect(scanQrBtn !== null).assertTrue();
      const cancelNodeBtn: Component = await driver.waitForComponent(ON.id('sheet_node_cancel'), 5000);
      await cancelNodeBtn.click();
      await wait(450);

      const aboutRow: Component = await driver.waitForComponent(ON.id('row_about'), 5000);
      await aboutRow.click();
      await wait(600);
      const closeAbout: Component = await driver.waitForComponent(ON.id('sheet_about_close'), 5000);
      await closeAbout.click();
      await wait(350);
    });
  });
}
