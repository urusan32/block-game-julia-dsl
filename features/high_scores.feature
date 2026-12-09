Feature: High scores
  The top 10 scores are kept in scores.txt as lines of "INITIALS SCORE LEVEL".
  A score that makes the top 10 asks for three initials.

  Scenario: No scores file means an empty list
    Given there is no scores file
    When the player presses Down
    And the player presses Enter
    Then the screen is "high scores"
    And the high score list is empty
    And the screen shows "---"

  Scenario: The scores file is loaded, sorted, and unreadable lines are skipped
    Given the scores file contains:
      """
      BEE 500 1
      ACE 12400 7
      this line is not a score
      CAT 3000 2
      dog 900 1
      EMU 70x 3
      """
    When the player presses Down
    And the player presses Enter
    Then the high score list is:
      | initials | score | level |
      | ACE      | 12400 | 7     |
      | CAT      | 3000  | 2     |
      | BEE      | 500   | 1     |
    And the screen shows "ACE"
    And the screen shows "12400"

  Scenario: Only the top 10 entries of the file are kept
    Given the scores file contains:
      """
      AAA 100 0
      BBB 200 0
      CCC 300 0
      DDD 400 0
      EEE 500 0
      FFF 600 0
      GGG 700 0
      HHH 800 0
      III 900 0
      JJJ 1000 0
      KKK 1100 1
      LLL 1200 1
      """
    Then the high score list is:
      | initials | score | level |
      | LLL      | 1200  | 1     |
      | KKK      | 1100  | 1     |
      | JJJ      | 1000  | 0     |
      | III      | 900   | 0     |
      | HHH      | 800   | 0     |
      | GGG      | 700   | 0     |
      | FFF      | 600   | 0     |
      | EEE      | 500   | 0     |
      | DDD      | 400   | 0     |
      | CCC      | 300   | 0     |

  Scenario: Entering initials for a new high score
    Given the scores file contains:
      """
      ACE 5000 4
      BEE 900 1
      """
    When the game ends with a score of 1200 at level 3
    Then the screen is "game over"
    And the screen shows "GAME OVER"
    And the screen shows "1200"
    And the screen shows "NEW HIGH SCORE"
    When the player types "ABC"
    And the player presses Backspace
    And the player types "D"
    Then the initials entered so far are "ABD"
    When the player presses Enter
    Then the screen is "high scores"
    And the high score list is:
      | initials | score | level |
      | ACE      | 5000  | 4     |
      | ABD      | 1200  | 3     |
      | BEE      | 900   | 1     |
    And place 2 is highlighted
    And the scores file contains exactly:
      """
      ACE 5000 4
      ABD 1200 3
      BEE 900 1
      """
    When the player presses Enter
    Then the screen is "main menu"

  Scenario: Initials are three letters
    Given there is no scores file
    When the game ends with a score of 50 at level 0
    And the player types "AB"
    And the player presses Enter
    Then the screen is "game over"
    When the player types "CDE"
    Then the initials entered so far are "ABC"
    When the player presses Space
    And the player presses Esc
    Then the initials entered so far are "ABC"
    And the screen is "game over"

  Scenario: A score that does not make the top 10 just returns to the menu
    Given the scores file contains:
      """
      AAA 9000 5
      BBB 9000 5
      CCC 9000 5
      DDD 9000 5
      EEE 9000 5
      FFF 9000 5
      GGG 9000 5
      HHH 9000 5
      III 9000 5
      JJJ 9000 5
      """
    When the game ends with a score of 9000 at level 5
    Then the screen shows "GAME OVER"
    And the screen does not show "NEW HIGH SCORE"
    When the player presses Enter
    Then the screen is "main menu"
    And the scores file contains exactly:
      """
      AAA 9000 5
      BBB 9000 5
      CCC 9000 5
      DDD 9000 5
      EEE 9000 5
      FFF 9000 5
      GGG 9000 5
      HHH 9000 5
      III 9000 5
      JJJ 9000 5
      """

  Scenario: Esc also returns to the menu when the score is not a high score
    Given the scores file contains:
      """
      AAA 9000 5
      BBB 9000 5
      CCC 9000 5
      DDD 9000 5
      EEE 9000 5
      FFF 9000 5
      GGG 9000 5
      HHH 9000 5
      III 9000 5
      JJJ 9000 5
      """
    When the game ends with a score of 10 at level 0
    And the player presses Esc
    Then the screen is "main menu"

  Scenario: A new high score pushes the lowest entry off a full list
    Given the scores file contains:
      """
      AAA 1000 1
      BBB 900 1
      CCC 800 1
      DDD 700 1
      EEE 600 1
      FFF 500 1
      GGG 400 1
      HHH 300 1
      III 200 1
      JJJ 100 1
      """
    When the game ends with a score of 950 at level 2
    And the player types "NEW"
    And the player presses Enter
    Then place 2 is highlighted
    And the scores file contains exactly:
      """
      AAA 1000 1
      NEW 950 2
      BBB 900 1
      CCC 800 1
      DDD 700 1
      EEE 600 1
      FFF 500 1
      GGG 400 1
      HHH 300 1
      III 200 1
      """
