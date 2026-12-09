Feature: Moving and rotating the falling piece
  Left and Right move the piece sideways, repeating after 170 ms and then
  every 50 ms while held. Z rotates counter-clockwise, X or Up clockwise.
  A rotation that does not fit tries the column offsets 0, -1, +1, -2, +2.

  Background:
    Given the piece sequence is T
    And a new game has started

  Scenario: Moving left and right
    When the player presses Left
    Then the falling piece covers columns 2-4
    When the player presses Right 3 times
    Then the falling piece covers columns 5-7

  Scenario: The walls stop the piece
    When the player presses Left 5 times
    Then the falling piece covers columns 0-2
    When the player presses Right 10 times
    Then the falling piece covers columns 7-9

  Scenario: Holding a direction repeats after 170 ms, then every 50 ms
    When the player holds Left
    Then the falling piece covers columns 2-4
    When 169 ms pass
    Then the falling piece covers columns 2-4
    When 1 ms passes
    Then the falling piece covers columns 1-3
    When 49 ms pass
    Then the falling piece covers columns 1-3
    When 1 ms passes
    Then the falling piece covers columns 0-2

  Scenario: Releasing the key stops the repeat
    When the player holds Right
    And 100 ms pass
    And the player releases Right
    And 500 ms pass
    Then the falling piece covers columns 4-6

  Scenario: Rotating clockwise with X
    When the player presses X
    Then the top rows are:
      """
      ....@.....
      ....@@....
      ....@.....
      """
    And the sound "rotate" plays

  Scenario: Rotating clockwise with Up
    When the player presses Up
    Then the top rows are:
      """
      ....@.....
      ....@@....
      ....@.....
      """

  Scenario: Rotating counter-clockwise with Z
    When the player presses Z
    Then the top rows are:
      """
      ....@.....
      ...@@.....
      ....@.....
      """

  Scenario: Four turns bring the piece back to where it started
    When the player presses X 4 times
    Then the top rows are:
      """
      ....@.....
      ...@@@....
      ..........
      """

  Scenario: A blocked rotation tries -1 before +1
    Given the top rows of the board are:
      """
      ..........
      ..........
      ....#.....
      """
    When the player presses X
    Then the top rows are:
      """
      ...@......
      ...@@.....
      ...@#.....
      """

  Scenario: A rotation that fits nowhere does nothing
    Given the top rows of the board are:
      """
      ..........
      ..........
      ##########
      """
    When the player presses X
    Then the top rows are:
      """
      ....@.....
      ...@@@....
      ##########
      """
    And no sound plays

  Scenario: The top of the board blocks an I piece from standing up at once
    Given an I piece is falling
    When the player presses X
    Then the top rows are:
      """
      ...@@@@...
      ..........
      """
    When 800 ms pass
    And the player presses X
    Then the top rows are:
      """
      .....@....
      .....@....
      .....@....
      .....@....
      ..........
      """

  Scenario: Rotating next to a wall shifts the piece away from it
    Given an I piece is falling
    When 800 ms pass
    And the player presses X
    And the player presses Left 5 times
    Then the falling piece covers columns 0-0
    When the player presses X
    Then the top rows are:
      """
      ..........
      ..........
      @@@@......
      ..........
      """
