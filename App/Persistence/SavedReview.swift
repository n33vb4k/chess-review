import Foundation
import ReviewCore
import SwiftData

/// A finished review, stored on the device with SwiftData.
///
/// The full `GameReview` is stored as one JSON blob rather than as related tables.
/// A review is written once and never edited, and we always load it whole, so a blob
/// is the simplest thing that works. The few fields shown in the list are copied
/// out as columns so the home screen doesn't decode every blob.
@Model
final class SavedReview {
  var id: UUID
  var createdAt: Date
  var white: String
  var black: String
  var result: String
  var whiteAccuracy: Double
  var blackAccuracy: Double
  @Attribute(.externalStorage) var reviewData: Data

  init(review: GameReview) throws {
    id = UUID()
    createdAt = .now
    white = review.game.info.white
    black = review.game.info.black
    result = review.game.info.result
    whiteAccuracy = review.accuracy(for: .white)
    blackAccuracy = review.accuracy(for: .black)
    reviewData = try JSONEncoder().encode(review)
  }

  var review: GameReview? { try? JSONDecoder().decode(GameReview.self, from: reviewData) }
}
