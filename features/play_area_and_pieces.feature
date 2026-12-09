Feature: Play area and pieces
  The play area is 10 blocks wide and 20 tall with no hidden rows. The seven
  four-block pieces come from a "bag of 7" randomizer.

  Scenario: A new game starts with an empty play area
    Given a new game has started
    Then the board is 10 columns wide and 20 rows tall
    And the board has no locked blocks

  Scenario Outline: Each piece starts centred in the top two rows
    Given the piece sequence is <piece>
    And a new game has started
    Then the falling piece is a <piece> piece
    And the top rows are:
      """
      <row 0>
      <row 1>
      ..........
      """

    Examples:
      | piece | row 0      | row 1      |
      | I     | ...@@@@... | .......... |
      | O     | ....@@.... | ....@@.... |
      | T     | ....@..... | ...@@@.... |
      | S     | ....@@.... | ...@@..... |
      | Z     | ...@@..... | ....@@.... |
      | J     | ...@...... | ...@@@.... |
      | L     | .....@.... | ...@@@.... |

  Scenario: Every group of 7 pieces holds each shape exactly once
    Given the game is running
    When 140 pieces are dealt
    Then every group of 7 pieces contains each shape once
    And the pieces are not always in the same order

  Scenario: The next piece is shown and released after the current one
    Given the piece sequence is T, I, O
    And a new game has started
    Then the falling piece is a T piece
    And the next piece is an I piece
    And the next piece is shown beside the play area
    When the player presses Space
    Then the falling piece is an I piece
    And the next piece is an O piece
