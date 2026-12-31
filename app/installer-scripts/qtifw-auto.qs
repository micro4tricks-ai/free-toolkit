// Unattended install for Qt Installer Framework 3.x setups (e.g. Avidemux), which have no silent switch.
// Usage: setup.exe --script "<this file>"   — clicks through every page with the defaults.
function Controller() {
    installer.autoRejectMessageBoxes();
    installer.setMessageBoxAutomaticAnswer("OverwriteTargetDirectory", QMessageBox.Yes);
    installer.setMessageBoxAutomaticAnswer("stopProcessesForUpdates", QMessageBox.Ignore);
    installer.installationFinished.connect(function () { gui.clickButton(buttons.NextButton); });
}
Controller.prototype.WelcomePageCallback = function () { gui.clickButton(buttons.NextButton, 3000); };
Controller.prototype.CredentialsPageCallback = function () { gui.clickButton(buttons.NextButton); };
Controller.prototype.IntroductionPageCallback = function () { gui.clickButton(buttons.NextButton); };
Controller.prototype.TargetDirectoryPageCallback = function () { gui.clickButton(buttons.NextButton); };
Controller.prototype.ComponentSelectionPageCallback = function () { gui.clickButton(buttons.NextButton); };
Controller.prototype.LicenseAgreementPageCallback = function () {
    var page = gui.currentPageWidget();
    if (page && page.AcceptLicenseRadioButton) { page.AcceptLicenseRadioButton.setChecked(true); }
    gui.clickButton(buttons.NextButton);
};
Controller.prototype.StartMenuDirectoryPageCallback = function () { gui.clickButton(buttons.NextButton); };
Controller.prototype.ReadyForInstallationPageCallback = function () { gui.clickButton(buttons.NextButton); };
Controller.prototype.FinishedPageCallback = function () {
    var page = gui.currentPageWidget();
    if (page && page.RunItCheckBox) { page.RunItCheckBox.setChecked(false); }
    gui.clickButton(buttons.FinishButton);
};
