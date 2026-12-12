//
//  MemorizeTimer.ViewModel.swift
//  Shuffle100
//
//  Created by Yoshifumi Sato on 2024/07/27.
//

import Foundation
import SwiftUI
import Combine
import AVFoundation

extension MemorizeTimer {
  class ViewModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    let totalSec: CGFloat
    let timeViewModel: MinSec.ViewModel
    let buttonViewModel: RecitePlayButton.ViewModel
    @Published private(set) var isButtonDisabled = false
    private var action2minLeft: (() -> Void)? = nil
    private var actionTimeOver: (() -> Void)? = nil
    private let actionAfterGameStartAnnounse: () -> Void
    let player2minites = AudioPlayerFactory.shared.preparePlayer(folder: "audio/sasara", file: "2minutesLeft", title: "競技開始2分前")
    let playerStgartGame = AudioPlayerFactory.shared.preparePlayer(folder: "audio/sasara", file: "timeToStartGame", title: "暗記時間終了")
    private var cancellables = Set<AnyCancellable>()
    
    init(totalSec: CGFloat,
         action2minLeft: (() -> Void)? = nil,
         actionTimeOver: (() -> Void)? = nil,
         completion: @escaping () -> Void = {}) {
      if let secStr = ProcessInfo.processInfo.environment["MEMORIZE_TIME_IN_SEC"],
         let secDouble = Double(secStr) {
        self.totalSec = CGFloat(secDouble)
      } else {
        print("xxx The environment variable is not set")
        self.totalSec = totalSec
      }
      self.timeViewModel = .init(startTime: self.totalSec, interval: 1)
      self.buttonViewModel = .init(type: .play)
      self.actionAfterGameStartAnnounse = completion
      super.init()
      self.action2minLeft = action2minLeft ?? { [weak self] in self?.announce2minutesLeft() }
      self.actionTimeOver = actionTimeOver ?? { [weak self] in self?.announceMemorizeTimeIsOver() }
      buildDataFlow()
    }
    
    convenience init(minutes: CGFloat) {
      let startTime = minutes * 60
      self.init(totalSec: startTime)
    }
    
    private func buildDataFlow() {
      buttonViewModel.output.$type
        .dropFirst()
        .sink { [weak self] value in
          if value == .pause {
            self?.timeViewModel.startTimer()
          } else {
            self?.timeViewModel.stopTimer()
          }
        }
        .store(in: &cancellables)
      
      timeViewModel.$timeTexts
        .dropFirst()
      //                .print("In Memorize Timer:")
        .sink { [weak self] timeTexts in
          switch timeTexts {
          case ("2", "00"):
            self?.action2minLeft?()
          case ("0", "00"):
            self?.actionTimeOver?()
          default:
            break
          }
        }.store(in: &cancellables)
    }
    
    private func announce2minutesLeft() {
      guard let player2minites = player2minites else {
        print("2分前アナウンス音声ファイルが見つかりません")
        return
      }

      Task { @MainActor [weak self, weak player2minites] in
        guard await AudioPlayerFactory.shared.setupAudioSession() else { return }
        guard self != nil, let player2minites else { return }
        player2minites.currentTime = 0.0
        _ = await AudioPlayerFactory.shared.startPlayback(player2minites)
      }
    }
    
    private func announceMemorizeTimeIsOver() {
      self.isButtonDisabled = true
      guard let playerStgartGame = playerStgartGame else {
        print("試合開始アナウンス音声ファイルが見つかりません")
        actionAfterGameStartAnnounse()
        return
      }

      Task { @MainActor [weak self, weak playerStgartGame] in
        guard await AudioPlayerFactory.shared.setupAudioSession() else {
          self?.actionAfterGameStartAnnounse()
          return
        }
        guard let self, let playerStgartGame else { return }
        playerStgartGame.currentTime = 0.0
        playerStgartGame.delegate = self
        guard await AudioPlayerFactory.shared.startPlayback(playerStgartGame) else {
          self.actionAfterGameStartAnnounse()
          return
        }
      }
    }
    
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
      guard let playerStgartGame = playerStgartGame else { return }
      guard player == playerStgartGame else { return }
      guard flag == true else { return }
      actionAfterGameStartAnnounse()
    }
  }
  
  
  
}


