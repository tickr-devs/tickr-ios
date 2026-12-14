import Foundation
import TickrKit

/// What the iOS app resolves through Factory, next to the shared services in TickrKit
/// (Dependencies.swift there). Views read the models from the SwiftUI environment; the models get
/// their services from the container.
extension Container {
  /// The one model behind every tab: polls the bot's status and queues commands.
  @MainActor
  var appModel: Factory<AppModel> {
    self { AppModel() }.singleton
  }

  /// The Chart tab's model: recorded days, bars and trades from the bot's API. A new one each time
  /// the tab builds its view, as before.
  @MainActor
  var chartModel: Factory<ChartModel> {
    self { ChartModel() }
  }

  /// The Activity tab's model: which day it shows and the recorded days of the calendar. A new one
  /// each time the tab builds its view.
  @MainActor
  var activityModel: Factory<ActivityModel> {
    self { ActivityModel() }
  }

  /// The open positions' marks from their bars, one for every screen that shows them (Home,
  /// Positions, Activity, Lab) while any of them is built: a screen opened while the link is down
  /// shows the figures the others read before (`AppModel.pricesAt`), never "—" for want of its
  /// own first read.
  @MainActor
  var positionsModel: Factory<PositionsModel> {
    self { PositionsModel() }.shared
  }

  /// The Lab tab's reads: the day's refusals and record, and the replay. A new one each time the tab builds its view.
  @MainActor
  var labModel: Factory<LabModel> {
    self { LabModel() }
  }

  /// The symbols the strategy is watching closely, for the Positions tab. A new one each time the
  /// tab builds its view.
  @MainActor
  var watchingModel: Factory<WatchingModel> {
    self { WatchingModel() }
  }

  /// The day Home shows: today or a recorded past day. One for the app, so the day stays chosen
  /// while other tabs are open.
  @MainActor
  var homeDayModel: Factory<HomeDayModel> {
    self { HomeDayModel() }.singleton
  }
}
