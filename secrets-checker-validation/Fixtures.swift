// Throwaway fixtures for validating Automattic/dangermattic#164. Not compiled, never merged.
// Lines marked FAKE must be flagged; lines marked LOOK-ALIKE must not.

enum SecretsCheckerValidation {
    static let awsKey = "AKIAIOSFODNN7EXAMPLE" // FAKE: AWS documented example key
    static let pem = "-----BEGIN RSA PRIVATE KEY-----" // FAKE: private key header only
    static let apiKey = "q8Zr2LkP0vW7xYt3NbM5cJh9F" // FAKE: random value, secret-like name
    static let clientSecret = "Zk4pR8sT1vX6yB3nM9qW2eD5" // FAKE: random value, secret-like name

    static let token = "123e4567-e89b-12d3-a456-426614174000" // LOOK-ALIKE: UUID
    static let accessTokenKey = "com.pocketcasts.accessTokenKey" // LOOK-ALIKE: reverse-DNS key name
    static let applicationPasswords = "wp/v2/users/me/application-passwords" // LOOK-ALIKE: API path
    static let apiKeyPlaceholder = "YOUR_API_KEY_HERE_1234567890" // LOOK-ALIKE: placeholder
    static let secretsSHA256 = "2b59604261053d2b57a805c53e3b727c43b750e821b587c0492dee7f717bab24" // LOOK-ALIKE: checksum
    static let password = "${DATABASE_PASSWORD_2024_PROD}" // LOOK-ALIKE: env reference
    static let tokenRefreshInterval = 3600 // LOOK-ALIKE: identifier
}
