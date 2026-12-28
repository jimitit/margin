import Testing

@testable import Margin

@Test func genuineFirstLaunch() {
  for completed in [false, true] {
    for hasKey in [false, true] {
      #expect(
        Onboarding.shouldOpen(completed: completed, hasKey: hasKey) == (!completed && !hasKey))
    }
  }
}

@Test func exactInstallPath() {
  #expect(Onboarding(path: "/Applications/Margin.app").installed)
  for path in [
    "/Volumes/Margin/Margin.app", "/Users/me/Applications/Margin.app",
    "/Applications/Margin.app.old", "/Users/me/Downloads/Margin.app",
  ] {
    #expect(!Onboarding(path: path).installed)
  }
}

@Test func setupProgress() {
  var state = Onboarding(path: "/Applications/Margin.app")
  state.saved = true
  #expect(!state.ready)
  state.tested = true
  #expect(!state.ready)
  state.skipped = true
  #expect(state.ready && !state.allowed)
  state.skipped = false
  state.allowed = true
  #expect(state.ready)
  state.tested = false
  #expect(!state.ready)
  state.tested = true
  state.path = "/Volumes/Margin/Margin.app"
  #expect(!state.ready)
}
