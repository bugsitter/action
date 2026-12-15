Feature: Test site

  Scenario: The home page links to the About page
    Given I am on the home page
    Then I see the heading "Bugsitter action test"
    When I open "About" from the menu
    Then I see the heading "About this test"
