//
//  GameStateManagerTests.swift
//  Shuffle100Tests
//
//  GameStateManager の状態遷移ロジックを検証する。
//  音声再生は MockAudioPlayerFactory を注入し、BaseViewModel の closure を
//  直接呼び出して「再生完了」をシミュレートする。
//

@testable import Shuffle100
import XCTest

final class GameStateManagerTests: XCTestCase {

  // MARK: - Helpers

  private func makeSettings(mode: ReciteMode = .normal, poemCount: Int = 3) -> Settings {
    let settings = Settings()
    settings.reciteMode = mode
    return settings
  }

  /// 決定論的に poem を並べた PoemSupplier を作る (shuffle=false)
  private func makeSupplier(poemCount: Int) -> PoemSupplier {
    let originals = PoemSupplier.originalPoems
    let deck = Array(originals.prefix(poemCount))
    return PoemSupplier(deck: deck, shuffle: false)
  }

  private func makeManager(
    mode: ReciteMode,
    strategy: GameStrategy,
    poemCount: Int = 3
  ) -> GameStateManager {
    let settings = makeSettings(mode: mode, poemCount: poemCount)
    let supplier = makeSupplier(poemCount: poemCount)
    return GameStateManager(
      settings: settings,
      store: StoreManager(),
      strategy: strategy,
      poemSupplier: supplier,
      audioPlayerFactory: MockAudioPlayerFactory()
    )
  }

  func test_startGameIfNeeded_preservesProgressAfterFirstStart() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    XCTAssertFalse(manager.hasStarted)

    manager.startGameIfNeeded()
    XCTAssertTrue(manager.hasStarted)
    manager.baseViewModel.playerFinishedAction?()
    let phaseAfterJoka = manager.phase
    XCTAssertNotEqual(phaseAfterJoka, .joka)

    manager.startGameIfNeeded()
    XCTAssertEqual(manager.phase, phaseAfterJoka)
    XCTAssertEqual(manager.poemSupplier.currentIndex, 1)
  }

  // MARK: - Normal Mode

  func test_normal_initialPhaseIsJoka() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    XCTAssertEqual(manager.phase, .joka)
  }

  func test_normal_afterJokaFinished_phaseIsKami1() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    manager.startGame()

    // 序歌の再生完了をシミュレート
    manager.baseViewModel.playerFinishedAction?()

    guard case .kami(let number, let counter) = manager.phase else {
      XCTFail("Expected .kami phase, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.currentIndex, 1)
    XCTAssertEqual(manager.poemSupplier.currentPoem?.number, number)
  }

  func test_normal_afterKamiFinished_phaseIsWaitingForShimo() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // .joka → .kami

    // 上の句終了
    manager.baseViewModel.playerFinishedAction?()

    guard case .waitingForShimo(_, let counter) = manager.phase else {
      XCTFail("Expected .waitingForShimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.side, .shimo,
                   "通常モードでは kami 終了後に supplier を shimo 側に進める")
  }

  func test_normal_playButtonTapped_transitionsToShimo() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami
    manager.baseViewModel.playerFinishedAction?()     // → .waitingForShimo

    // 再生ボタンタップ
    manager.baseViewModel.playButtonTappedAfterFinishedReciting?()

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.side, .shimo)
  }

  func test_normal_skipDuringKami_transitionsDirectlyToShimo() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)

    // kami 中の skip = 直接 shimo へ (waitingForShimo を経由しない)
    manager.baseViewModel.skipToNextScreenAction?()

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
  }

  func test_normal_afterShimoFinished_advancesToNextKami() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .waitingForShimo(1)
    manager.baseViewModel.playButtonTappedAfterFinishedReciting?()  // → .shimo(1)

    manager.baseViewModel.playerFinishedAction?()     // shimo 終了 → 次の kami

    guard case .kami(_, let counter) = manager.phase else {
      XCTFail("Expected .kami, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 2)
    XCTAssertEqual(manager.poemSupplier.currentIndex, 2)
  }

  func test_normal_lastShimoFinished_transitionsToGameEnd() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy(), poemCount: 1)
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .waitingForShimo(1)
    manager.baseViewModel.playButtonTappedAfterFinishedReciting?()  // → .shimo(1)

    manager.baseViewModel.playerFinishedAction?()     // 最後の shimo 終了

    XCTAssertEqual(manager.phase, .gameEnd)
  }

  // MARK: - Beginner Mode

  func test_beginner_afterKami_autoAdvancesToShimo() {
    let manager = makeManager(mode: .beginner, strategy: BeginnerGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)

    manager.baseViewModel.playerFinishedAction?()     // kami 終了 → shimo (自動)

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
  }

  func test_beginner_afterShimo_presentsWhatsNext() {
    let manager = makeManager(mode: .beginner, strategy: BeginnerGameStrategy())
    var presentedPoem: Poem?
    manager.onPresentWhatsNext = { presentedPoem = $0 }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)

    guard case .whatsNext(_, let counter) = manager.phase else {
      XCTFail("Expected .whatsNext, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertNotNil(presentedPoem)
  }

  func test_beginner_lastShimoFinished_stillPresentsWhatsNext() {
    // 最後の歌でも WhatsNext が表示される (ゲーム終了判定は goNext で行う)
    let manager = makeManager(mode: .beginner, strategy: BeginnerGameStrategy(), poemCount: 1)
    var presentedCount = 0
    manager.onPresentWhatsNext = { _ in presentedCount += 1 }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)

    guard case .whatsNext = manager.phase else {
      XCTFail("Expected .whatsNext even for last poem, got \(manager.phase)")
      return
    }
    XCTAssertEqual(presentedCount, 1)
  }

  func test_beginner_goNext_withNextPoem_transitionsToKami() {
    let manager = makeManager(mode: .beginner, strategy: BeginnerGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()
    manager.baseViewModel.playerFinishedAction?()
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)

    manager.handleGoNext()

    guard case .kami(_, let counter) = manager.phase else {
      XCTFail("Expected .kami, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 2)
  }

  func test_beginner_goNext_withoutNextPoem_transitionsToGameEnd() {
    let manager = makeManager(mode: .beginner, strategy: BeginnerGameStrategy(), poemCount: 1)
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()
    manager.baseViewModel.playerFinishedAction?()
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)

    manager.handleGoNext()

    XCTAssertEqual(manager.phase, .gameEnd)
  }

  // MARK: - Nonstop Mode

  func test_nonstop_continuousPlayback_afterShimoGoesToNextKami() {
    let manager = makeManager(mode: .nonstop, strategy: NonstopGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)  (auto)

    guard case .shimo(_, let c1) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(c1, 1)

    manager.baseViewModel.playerFinishedAction?()     // → .kami(2)

    guard case .kami(_, let c2) = manager.phase else {
      XCTFail("Expected .kami, got \(manager.phase)")
      return
    }
    XCTAssertEqual(c2, 2)
  }

  // MARK: - Nonstop Shimo Mode

  func test_nonstopShimo_afterJokaGoesDirectlyToFirstShimo() {
    let manager = makeManager(mode: .nonstopShimo, strategy: NonstopShimoGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.side, .shimo)
  }

  func test_nonstopShimo_afterShimoGoesToNextShimo() {
    let manager = makeManager(mode: .nonstopShimo, strategy: NonstopShimoGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(2)

    guard case .shimo(let number, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 2)
    XCTAssertEqual(manager.poemSupplier.currentPoem?.number, number)
    XCTAssertEqual(manager.poemSupplier.side, .shimo)
  }

  func test_nonstopShimo_afterLastShimoGoesToGameEnd() {
    let manager = makeManager(
      mode: .nonstopShimo,
      strategy: NonstopShimoGameStrategy(),
      poemCount: 1
    )
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .gameEnd

    XCTAssertEqual(manager.phase, .gameEnd)
  }

  func test_nonstopShimo_skipDuringShimoGoesToNextShimo() {
    let manager = makeManager(mode: .nonstopShimo, strategy: NonstopShimoGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)

    manager.baseViewModel.skipToNextScreenAction?()  // → .shimo(2)

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 2)
  }

  func test_nonstopShimo_rewindDuringSecondShimoGoesToPreviousShimo() {
    let manager = makeManager(mode: .nonstopShimo, strategy: NonstopShimoGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(2)

    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.side, .shimo)
  }

  // MARK: - Hokkaido Mode

  func test_hokkaido_afterJoka_goesDirectlyToShimo() {
    let manager = makeManager(mode: .hokkaido, strategy: HokkaidoGameStrategy())
    manager.startGame()

    manager.baseViewModel.playerFinishedAction?()     // 序歌 → shimo(1)

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.side, .shimo)
  }

  func test_hokkaido_afterShimo_presentsWhatsNext() {
    let manager = makeManager(mode: .hokkaido, strategy: HokkaidoGameStrategy())
    var presented = 0
    manager.onPresentWhatsNext = { _ in presented += 1 }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)

    guard case .whatsNext = manager.phase else {
      XCTFail("Expected .whatsNext, got \(manager.phase)")
      return
    }
    XCTAssertEqual(presented, 1)
  }

  func test_hokkaido_goNext_entersShimoRefrainBeforeAdvance() {
    let manager = makeManager(mode: .hokkaido, strategy: HokkaidoGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)

    manager.handleGoNext()

    guard case .shimoRefrainBeforeAdvance(_, let counter) = manager.phase else {
      XCTFail("Expected .shimoRefrainBeforeAdvance, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
  }

  func test_hokkaido_afterShimoRefrainFinished_goesToNextShimoDirectly() {
    let manager = makeManager(mode: .hokkaido, strategy: HokkaidoGameStrategy())
    var presented = 0
    manager.onPresentWhatsNext = { _ in presented += 1 }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)
    XCTAssertEqual(presented, 1)

    manager.handleGoNext()                            // → .shimoRefrainBeforeAdvance(1)
    manager.baseViewModel.playerFinishedAction?()     // refrain 終了 → .shimo(2) (WhatsNext を挟まない)

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 2)
    XCTAssertEqual(presented, 1, "refrain 終了直後に WhatsNext を再表示してはいけない")
  }

  func test_hokkaido_goNextOnLastPoem_transitionsToGameEnd() {
    let manager = makeManager(mode: .hokkaido, strategy: HokkaidoGameStrategy(), poemCount: 1)
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)

    manager.handleGoNext()

    XCTAssertEqual(manager.phase, .gameEnd)
  }

  // MARK: - Rewind

  func test_normal_rewindOnJoka_callsBackToHome() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    var backCalled = false
    manager.onBackToHome = { backCalled = true }

    manager.startGame()
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()

    XCTAssertTrue(backCalled)
  }

  func test_normal_rewindOnKami_goesBackToPreviousPoemShimo() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .waitingForShimo(1)
    manager.baseViewModel.playButtonTappedAfterFinishedReciting?()  // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .kami(2)

    // .kami(2) で rewind → 1首目の下の句に戻る
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo after rewind from kami, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.currentIndex, 1)
    XCTAssertEqual(manager.poemSupplier.side, .shimo)
  }

  func test_normal_rewindOnFirstKami_callsBackToHome() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    var backCalled = false
    manager.onBackToHome = { backCalled = true }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)

    // 1首目の上の句冒頭で rewind → ホームへ
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()

    XCTAssertTrue(backCalled)
  }

  func test_hokkaido_rewindDuringShimo_goesBackToPreviousShimo() {
    let manager = makeManager(mode: .hokkaido, strategy: HokkaidoGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)
    manager.handleGoNext()                            // → .shimoRefrainBeforeAdvance(1)
    manager.baseViewModel.playerFinishedAction?()     // refrain 終了 → .shimo(2)

    // .shimo(2) で rewind → 1首目の下の句に戻る
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()

    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo after rewind, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.currentIndex, 1)
  }

  // MARK: - PostMortem (感想戦)

  func test_postMortem_resetsSupplierAndRestartsFromJoka() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy(), poemCount: 1)
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .waitingForShimo(1)
    manager.baseViewModel.playButtonTappedAfterFinishedReciting?()  // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .gameEnd
    XCTAssertEqual(manager.phase, .gameEnd)

    // 感想戦開始 (startPostMortemAction 経由)
    manager.baseViewModel.recitePoemViewModel.startPostMortemAction?()

    XCTAssertEqual(manager.phase, .joka)
    XCTAssertEqual(manager.poemSupplier.currentIndex, 0)
  }

  func test_postMortem_showGameEndViewResetToFalse() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy(), poemCount: 1)
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .waitingForShimo(1)
    manager.baseViewModel.playButtonTappedAfterFinishedReciting?()  // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .gameEnd
    XCTAssertTrue(manager.baseViewModel.output.showGameEndView,
                  "ゲーム終了時に showGameEndView が true になっていること")

    // 感想戦開始
    manager.baseViewModel.recitePoemViewModel.startPostMortemAction?()

    XCTAssertEqual(manager.phase, .joka)
    XCTAssertFalse(manager.baseViewModel.output.showGameEndView,
                   "感想戦開始後に showGameEndView が false にリセットされること")
  }

  func test_normal_rewindDuringShimo_goesBackToKami() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .waitingForShimo(1)
    manager.baseViewModel.playButtonTappedAfterFinishedReciting?()  // → .shimo(1)

    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()

    guard case .kami(_, let counter) = manager.phase else {
      XCTFail("Expected .kami after rewind, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)
    XCTAssertEqual(manager.poemSupplier.side, .kami)
  }

  // MARK: - Rewind Regression (旧 Coordinator テストからの移行)

  func test_normal_consecutiveRewinds_fromSecondPoemKami_doNotGoBackToHome() {
    let manager = makeManager(mode: .normal, strategy: NormalGameStrategy())
    var backCalled = false
    manager.onBackToHome = { backCalled = true }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .waitingForShimo(1)
    manager.baseViewModel.playButtonTappedAfterFinishedReciting?()  // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .kami(2)

    // 1回目の rewind: .kami(2) → .shimo(1)
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()
    guard case .shimo(_, let c1) = manager.phase else {
      XCTFail("Expected .shimo after first rewind, got \(manager.phase)")
      return
    }
    XCTAssertEqual(c1, 1)

    // 2回目の rewind: .shimo(1) → .kami(1)
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()
    guard case .kami(_, let c2) = manager.phase else {
      XCTFail("Expected .kami after second rewind, got \(manager.phase)")
      return
    }
    XCTAssertEqual(c2, 1)

    XCTAssertFalse(backCalled, "連続 rewind でホームに戻ってはいけない")
  }

  func test_beginner_rewindThenShimoFinished_reopensWhatsNext() {
    let manager = makeManager(mode: .beginner, strategy: BeginnerGameStrategy())
    var presentedCount = 0
    manager.onPresentWhatsNext = { _ in presentedCount += 1 }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .kami(1)
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)
    XCTAssertEqual(presentedCount, 1)

    manager.handleGoNext()                            // → .kami(2)
    // .kami(2) で rewind → 1首目の下の句に戻る
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()
    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo after rewind, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)

    // 戻った下の句の再生完了 → WhatsNext が再度表示される
    manager.baseViewModel.playerFinishedAction?()
    guard case .whatsNext(_, let wc) = manager.phase else {
      XCTFail("Expected .whatsNext after rewind shimo finished, got \(manager.phase)")
      return
    }
    XCTAssertEqual(wc, 1)
    XCTAssertEqual(presentedCount, 2,
                   "rewind 後の下の句完了で WhatsNext が再表示される必要がある")
  }

  func test_hokkaido_rewindThenShimoFinished_reopensWhatsNext() {
    let manager = makeManager(mode: .hokkaido, strategy: HokkaidoGameStrategy())
    var presentedCount = 0
    manager.onPresentWhatsNext = { _ in presentedCount += 1 }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)
    manager.baseViewModel.playerFinishedAction?()     // → .whatsNext(1)
    XCTAssertEqual(presentedCount, 1)

    manager.handleGoNext()                            // → .shimoRefrainBeforeAdvance(1)
    manager.baseViewModel.playerFinishedAction?()     // refrain 終了 → .shimo(2)

    // .shimo(2) で rewind → 1首目の下の句に戻る
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()
    guard case .shimo(_, let counter) = manager.phase else {
      XCTFail("Expected .shimo after rewind, got \(manager.phase)")
      return
    }
    XCTAssertEqual(counter, 1)

    // 戻った下の句の再生完了 → WhatsNext が再度表示される
    manager.baseViewModel.playerFinishedAction?()
    guard case .whatsNext(_, let wc) = manager.phase else {
      XCTFail("Expected .whatsNext after rewind shimo finished, got \(manager.phase)")
      return
    }
    XCTAssertEqual(wc, 1)
    XCTAssertEqual(presentedCount, 2,
                   "rewind 後の下の句完了で WhatsNext が再表示される必要がある")
  }

  func test_hokkaido_rewindOnFirstPoem_callsBackToHome() {
    let manager = makeManager(mode: .hokkaido, strategy: HokkaidoGameStrategy())
    var backCalled = false
    manager.onBackToHome = { backCalled = true }

    manager.startGame()
    manager.baseViewModel.playerFinishedAction?()     // → .shimo(1)

    // 1首目の下の句で rewind → ホームに戻る
    manager.baseViewModel.recitePoemViewModel.backToPreviousAction?()

    XCTAssertTrue(backCalled,
                  "北海道モード1首目の rewind でホームに戻る必要がある")
  }

  // MARK: - Fake Mode Wiring (自動生成 Supplier)

  /// fakeMode = true のとき、GameStateManager が内部生成する PoemSupplier に
  /// addFakePoems() が適用され deck サイズが倍増することを検証する。
  func test_init_whenFakeModeTrue_autoSupplierHasFakePoemsAdded() {
    let settings = Settings()
    settings.reciteMode = .normal
    settings.state100 = SelectedState100.createOf(bool: false)
      .selectOf(number: 2)
      .selectOf(number: 5)
    settings.fakeMode = true

    // 意図的に poemSupplier を渡さず、init 内の自動生成パスを通す
    let manager = GameStateManager(
      settings: settings,
      store: StoreManager(),
      strategy: NormalGameStrategy(),
      audioPlayerFactory: MockAudioPlayerFactory()
    )

    XCTAssertEqual(manager.poemSupplier.size, 4,
                   "fakeMode 有効時は選択札 (2) + 偽札 (2) = 4 首になる")
  }

  /// fakeMode = false のときは addFakePoems() が呼ばれず、
  /// deck サイズは選択したとおりのままであることを検証する (回帰防止)。
  func test_init_whenFakeModeFalse_autoSupplierKeepsOriginalSize() {
    let settings = Settings()
    settings.reciteMode = .normal
    settings.state100 = SelectedState100.createOf(bool: false)
      .selectOf(number: 2)
      .selectOf(number: 5)
    settings.fakeMode = false

    let manager = GameStateManager(
      settings: settings,
      store: StoreManager(),
      strategy: NormalGameStrategy(),
      audioPlayerFactory: MockAudioPlayerFactory()
    )

    XCTAssertEqual(manager.poemSupplier.size, 2,
                   "fakeMode 無効時は選択札 2 首のまま")
  }
}
