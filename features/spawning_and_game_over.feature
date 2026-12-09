Feature: Spawning and game over
  A new piece starts centred in the top two rows. If that is blocked, the game
  tries column offsets 0, -1, +1, -2, +2, ... in the top rows. If no position
  fits, the game ends.

  Background:
    Given the piece sequence is T, O
    And a new game has started
    And there is no falling piece

  Scenario: A piece starts at the centre when it is free
    When the next piece is released
    Then the top rows are:
      """
      ....@@....
      ....@@....
      """

  Scenario: A blocked piece tries the left side before the right
    Given the top rows of the board are:
      """
      .....#....
      """
    When the next piece is released
    Then the top rows are:
      """
      ...@@#....
      ...@@.....
      """

  Scenario: A blocked piece moves right when the left is blocked too
    Given the top rows of the board are:
      """
      ....#.....
      """
    When the next piece is released
    Then the top rows are:
      """
      ....#@@...
      .....@@...
      """

  Scenario: The game looks as far as it must for a free place
    Given the top rows of the board are:
      """
      ..########
      ..########
      """
    When the next piece is released
    Then the top rows are:
      """
      @@########
      @@########
      """
    And the screen is "playing"

  Scenario: The game ends when no starting place fits
    Given the top rows of the board are:
      """
      #.#.#.#.#.
      """
    When the next piece is released
    Then the screen is "game over"
    And the screen shows "GAME OVER"
    And the sound "game_over" plays
    And no music is playing
