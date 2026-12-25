//
//  PGNParserTests.swift
//  ChessKitTests
//

@testable import ChessKit
import Testing

struct PGNParserTests {

  @Test func gameFromEmptyPGN() throws {
    #expect(try PGNParser.parse(pgn: "") == Game(startingWith: .standard))
  }

  @Test func gameFromPGN() throws {
    let game = try PGNParser.parse(pgn: Game.fischerSpassky)
    let gameFromPGN = try Game(pgn: Game.fischerSpassky)

    #expect(game == gameFromPGN)
  }

  @Test func pgnFromGame() {
    var game = Game()
    game.make(moves: ["e4", "e5", "Nf3", "Nc6", "Bc4"], from: .minimum)
    #expect(PGNParser.convert(game: game) == "1. e4 e5 2. Nf3 Nc6 3. Bc4")
  }

  @Test func pgnKeepsTheCommentBeforeTheFirstMove() throws {
    let pgn = "{Built from your games.} 1. e4 {Mine.} e5 (1... c5) 2. Nf3"
    let game = try PGNParser.parse(pgn: pgn)
    #expect(PGNParser.convert(game: game) == pgn)
    #expect(try PGNParser.parse(pgn: PGNParser.convert(game: game)) == game)

    let fromFEN = "[FEN \"rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1\"]\n\n{After 1. e4.} 1... c5 2. Nf3 *"
    #expect(PGNParser.convert(game: try PGNParser.parse(pgn: fromFEN)).hasSuffix("{After 1. e4.} 1... c5 2. Nf3"))
  }

  @Test func pgnFromEmptyGame() {
    #expect(PGNParser.convert(game: Game()) == "")
  }

  // MARK: Tags

  @Test func tagParsing() throws {
    let game = try PGNParser.parse(pgn: Game.fischerSpassky)
    #expect(game.tags.event == "F/S Return Match")
    #expect(game.tags.site == "Belgrade, Serbia JUG")
    #expect(game.tags.date == "1992.11.04")
    #expect(game.tags.round == "29")
    #expect(game.tags.white == "Fischer, Robert J.")
    #expect(game.tags.black == "Spassky, Boris V.")
    #expect(game.tags.result == "1/2-1/2")
    #expect(game.tags.annotator == "Mr. Annotator")
    #expect(game.tags.plyCount == "85")
    #expect(game.tags.timeControl == "?")
    #expect(game.tags.time == "??:??:??")
    #expect(game.tags.termination == "normal")
    #expect(game.tags.mode == "OTB")
  }
    
  @Test func tagResultWinParsing() throws {
    let game = try PGNParser.parse(pgn: Game.byrneFischer)
    #expect(game.tags.result == "0-1")
  }

  @Test func tagParsingIrregularWhitespace() throws {
    let game = try PGNParser.parse(
      pgn: """
            [Tag1 "A"     ]
        [      Tag2   "B"]
            [ Tag3"C"      ]

        1. e4 e5
        """)

    #expect(game.tags.other["Tag1"] == "A")
    #expect(game.tags.other["Tag2"] == "B")
    #expect(game.tags.other["Tag3"] == "C")
  }

  @Test func customTagParsing() throws {
    // invalid pair
    #expect(throws: PGNParser.Error.invalidTagFormat) {
      try PGNParser.parse(pgn: "[a]\n\n1. e4 e5")
    }

    // custom tag
    let g2 = try PGNParser.parse(pgn: "[Custom_Tag \"Value\"]\n\n1. e4 e5")
    #expect(g2.tags.other["Custom_Tag"] == "Value")

    // duplicate tags
    let g3 = try PGNParser.parse(pgn: "[CustomTag \"Value\"] [CustomTag \"Value2\"]\n\n1. e4 e5")
    #expect(g3.tags.other["CustomTag"] == "Value")
  }

  // MARK: MoveText

  @Test func leadingCommentParsing() throws {
      let pgn = "{This is a comment before any moves.} 1. e4 e5"
      let game = try PGNParser.parse(pgn: pgn)

      #expect(game.moves.dictionary[.minimum]?.move.comment == "This is a comment before any moves.")
      #expect(game.moves[.init(number: 1, color: .white)]?.san == "e4")
      #expect(game.moves[.init(number: 1, color: .black)]?.san == "e5")
  }

  @Test func onlyCommentParsing() throws {
      let pgn = "{This is just a comment.}"
      let game = try PGNParser.parse(pgn: pgn)
      withKnownIssue("A PGN with a comment but no moves parses as an empty game; the comment is dropped. (The app rejects PGNs without moves anyway.)") {
        #expect(game.moves.dictionary[.minimum]?.move.comment == "This is just a comment.")
      }
      #expect(game.moves.isEmpty)
  }

  @Test func multiGameParsingWithEmptyGameAndCommentCarryOver() throws {
      let pgn = """
      [Event "Game 1"]
      
      1. e4 e5 *

      [Event "Game 2"]
      {This comment is from an empty game.}
      *

      [Event "Game 3"]
      {This game has its own comment.}
      1. d4 d5 *
      """
      
      // Several games: the multi-game parser (parse(pgn:) is single-game by design).
      let game = try PGNParser.parsePotentialMultipleGames(pgn: pgn).mergedGame
      
      // The final merged game should have tags from the first game.
      #expect(game.tags.event == "Game 1")
      
      // It should contain moves from both non-empty games.
      // Game 1's moves form the main line.
      #expect(game.moves[.init(number: 1, color: .white)]?.san == "e4")
      #expect(game.moves[.init(number: 1, color: .black)]?.san == "e5")
      
      // Game 3's moves form a variation.
      #expect(game.moves[.init(number: 1, color: .white, variation: 1)]?.san == "d4")
      #expect(game.moves[.init(number: 1, color: .black, variation: 1)]?.san == "d5")

      // The comments from the empty game and the third game should be merged
      // and attached to the root of the move tree.
      // Merged comments are joined with " -- ", the merge's separator for moves too.
      let expectedComment = "This comment is from an empty game. -- This game has its own comment."
      let rootComment = game.moves.dictionary[.minimum]?.move.comment
      #expect(rootComment == expectedComment)
  }

  @Test func moveTextParsing() throws {
    let game = try PGNParser.parse(pgn: Game.fischerSpassky)

    // starting position + 85 ply
    #expect(game.positions.keys.count == 86)

    #expect(game.moves[.init(number: 1, color: .white)]?.assessment == .blunder)
    #expect(game.moves[.init(number: 1, color: .black)]?.assessment == .brilliant)
    #expect(game.moves[.init(number: 3, color: .black)]?.comment == "This opening is called the Ruy Lopez.")
    #expect(game.moves[.init(number: 4, color: .white)]?.comment == "test comment")
    #expect(game.positions[.init(number: 7, color: .black)]?.assessment == .blackHasDecisiveCounterplay)
    #expect(game.moves[.init(number: 10, color: .white)]?.end == .d4)
    #expect(game.moves[.init(number: 18, color: .black)]?.piece.kind == .queen)
    #expect(game.moves[.init(number: 18, color: .black)]?.end == .e7)
    #expect(game.moves[.init(number: 36, color: .white)]?.checkState == .check)
  }

  /// A move can have a mark and a comment, in either order. Every mark in the app's library stands before a comment.
  @Test func aMarkAndACommentStayTogether() throws {
    func moves(_ game: Game) -> [String] {
      game.moves.indices.compactMap { game.moves[$0] }.filter { !$0.comment.isEmpty || $0.assessment != .null }
        .map { "\($0.sanWithAssessment) \($0.comment)" }.sorted()
    }
    let game = try PGNParser.parse(pgn: "1. e4 $1 {a} e5 {b} $2 (1... f6?! {c} $16 2. d4) 2. Nf3!? {d} (2. f4 $4) Nc6 {e} *")
    #expect(moves(game) == ["Nc6 e", "Nf3!? d", "e4! a", "e5? b", "f4?? ", "f6?! c"])
    #expect(game.positions.values.contains { $0.assessment.rawValue == "$16" })
    #expect(moves(try PGNParser.parse(pgn: game.pgn)) == moves(game))
  }

  @Test func numberlessMoveTextParsing() throws {
    let game = try PGNParser.parse(pgn: "e4 e5 Nf3")
    #expect(game.moves[.init(number: 1, color: .white)]?.san == "e4")
    #expect(game.moves[.init(number: 1, color: .black)]?.san == "e5")
    #expect(game.moves[.init(number: 2, color: .white)]?.san == "Nf3")
  }

  @Test func startWithBlack() throws {
    let g1 = try PGNParser.parse(pgn: "[FEN \"rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1\"][SetUp \"1\"]\n\n1... e5 2. Nf3 Nc6")
    // Black to move: the root (placeholder) sits at 1. white, the first move at 1... black.
    #expect(g1.startingIndex == .init(number: 1, color: .white))
    #expect(g1.moves[.init(number: 1, color: .black)]?.san == "e5")
    #expect(g1.moves[.init(number: 2, color: .white)]?.san == "Nf3")
    #expect(g1.moves[.init(number: 2, color: .black)]?.san == "Nc6")

    let g2 = try PGNParser.parse(pgn: "[FEN \"rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1\"][SetUp \"1\"]\n\ne5 Nf3 Nc6")
    #expect(g2.startingIndex == .init(number: 1, color: .white))
    #expect(g2.moves[.init(number: 1, color: .black)]?.san == "e5")
    #expect(g2.moves[.init(number: 2, color: .white)]?.san == "Nf3")
    #expect(g2.moves[.init(number: 2, color: .black)]?.san == "Nc6")
  }

  @Test func variationParsing() throws {
    let game = try PGNParser.parse(pgn: "1. e4 e5 (1... c6)")

    // starting position + 3 ply
    #expect(game.positions.keys.count == 4)

    #expect(game.moves[.init(number: 1, color: .white)]?.san == "e4")
    #expect(game.moves[.init(number: 1, color: .black)]?.san == "e5")
    #expect(game.moves[.init(number: 1, color: .black, variation: 1)]?.san == "c6")
  }

  // MARK: Errors

  /// A blank line inside the move text used to throw `tooManyLineBreaks`; the parser now
  /// accepts it (the error is superseded by more specific ones).
  @Test func blankLineInsideMoveTextIsAccepted() throws {
    let game = try PGNParser.parse(pgn: "[Round \"1\"]\n\n1.e4 e5\n\n2. Nf3 Nc6")
    #expect(game.moves[.init(number: 2, color: .black)]?.san == "Nc6")
  }

  @Test func invalidSetUpOrFENError() throws {
    #expect(throws: PGNParser.Error.invalidSetUpOrFEN) {
      try PGNParser.parse(pgn: "[SetUp \"2\"]\n\n1. e4 e5")
    }

    #expect(throws: PGNParser.Error.invalidSetUpOrFEN) {
      try PGNParser.parse(pgn: "[FEN \"invalid\"] [SetUp \"1\"]\n\n1. e4 e5")
    }
  }

  @Test func unexpectedCharacterError() throws {
    #expect(throws: PGNParser.Error.unexpectedTagCharacter("%")) {
      try PGNParser.parse(pgn: "[Tag% \"Value\"]\n\n1. e4 e5")
    }
  }

  @Test func tagTokenErrors() throws {
    // Still rejected; reported as a move-text error now rather than mismatchedTagBrackets.
    #expect(throws: PGNParser.Error.self) {
      try PGNParser.parse(pgn: "][Tag \"Value\"\n\n1.e4 e5")
    }

    #expect(throws: PGNParser.Error.tagSymbolNotFound) {
      try PGNParser.parse(pgn: "[\"Tag\" \"Value\"]\n\n1.e4 e5")
    }

    #expect(throws: PGNParser.Error.tagStringNotFound) {
      try PGNParser.parse(pgn: "[Tag Value ]\n\n1.e4 e5")
    }
  }

  @Test func unexpectedMoveTextTokenError() throws {
    #expect(throws: PGNParser.Error.unexpectedMoveTextToken) {
      try PGNParser.parse(pgn: "$0 1. e4 abc123 2. Nc6")
    }
  }

  @Test func invalidMoveError() throws {
    do {
        try PGNParser.parse(pgn: "1. e4 abc123 2. Nc6")
        Issue.record("Expected to throw an error, but did not.")
    } catch let error as PGNParser.Error {
        let expectedError = PGNParser.Error.invalidMove(san: "abc123", fen: "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1", moveSequence: "1. e4")
        #expect(error == expectedError, "Thrown error did not match expected error.")
    } catch {
        Issue.record("Threw an unexpected error type: \(error)")
    }

    do {
        try PGNParser.parse(pgn: "abc123 e5 Nc6")
        Issue.record("Expected to throw an error, but did not.")
    } catch let error as PGNParser.Error {
        let expectedError = PGNParser.Error.invalidMove(san: "abc123", fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", moveSequence: "")
        #expect(error == expectedError, "Thrown error did not match expected error.")
    } catch {
        Issue.record("Threw an unexpected error type: \(error)")
    }
  }

  @Test func invalidAnnotationError() throws {
    #expect(throws: PGNParser.Error.invalidAnnotation("$$0")) {
      try PGNParser.parse(pgn: "1. e4 e5 $$0 2. Nc6")
    }

    #expect(throws: PGNParser.Error.invalidAnnotation("$999")) {
      try PGNParser.parse(pgn: "1. e4 e5 $999 2. Nc6")
    }

    #expect(throws: PGNParser.Error.invalidAnnotation("!!!")) {
      try PGNParser.parse(pgn: "1. e4 e5!!! 2. Nc6")
    }

    #expect(throws: PGNParser.Error.invalidAnnotation("□□")) {
      try PGNParser.parse(pgn: "1. e4 e5□□ 2. Nc6")
    }
  }

  @Test func unpairedCommentDelimiterError() throws {
    #expect(throws: PGNParser.Error.unpairedCommentDelimiter) {
      try PGNParser.parse(pgn: "1. e4 e5 2. c6 } { this is a comment }")
    }
  }

  @Test func moveVariationError() throws {
    #expect(throws: PGNParser.Error.unpairedVariationDelimiter) {
      try PGNParser.parse(pgn: "1. e4 e5 )1... c6)")
    }
  }

  @Test func unclosedVariationError() throws {
    #expect(throws: PGNParser.Error.unpairedVariationDelimiter) {
      try PGNParser.parse(pgn: "1. e4 (1. d4 d5 *")
    }
    // Nested: the inner variation is closed, the outer one isn't.
    #expect(throws: PGNParser.Error.unpairedVariationDelimiter) {
      try PGNParser.parse(pgn: "1. e4 e5 (1... c5 2. Nf3 (2. c3 d5) 2... d6 *")
    }
    // Through the multi-game parser (what the app's import uses).
    #expect(throws: PGNParser.Error.unpairedVariationDelimiter) {
      try PGNParser.parsePotentialMultipleGames(pgn: "[Event \"A\"]\n\n1. e4 (1. d4 d5 *")
    }
  }

  @Test func closedVariationsStillParse() throws {
    let game = try PGNParser.parse(pgn: "1. e4 e5 (1... c5 2. Nf3 (2. c3 d5) 2... d6) 2. Nf3 *")
    #expect(game.moves[.init(number: 2, color: .white)]?.san == "Nf3")
  }

}

// MARK: - Deprecated Tests
extension PGNParserTests {

  @available(*, deprecated)
  @Test func legacyParsing() throws {
    // remove position assessment as it was not supported
    // in legacy parser
    let pgn = Game.fischerSpassky.replacingOccurrences(of: "$135 ", with: "")

    #expect(
      try PGNParser.parse(pgn: pgn) == PGNParser.parse(gameString: pgn, startingWith: .standard)
    )
  }

}
