# Spec Delta

## MODIFIED Requirements

### Requirement: User logs out
The app SHALL log out of the machine on request, close the connection and return to the connection screen, so that the next person can connect.

#### Scenario: Logout
- **WHEN** the logged-in user logs out and the machine confirms
- **THEN** the connection is closed and the connection screen appears, searching again, without a connection-lost message

#### Scenario: Machine had already logged the user out
- **WHEN** the user logs out and the machine refuses because it has already logged the user out
- **THEN** the connection is closed and the connection screen appears, searching again, without an error message
