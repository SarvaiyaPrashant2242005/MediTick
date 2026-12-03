enum PasswordStrength {
  empty,
  weak,
  fair,
  good,
  strong;

  String get label => switch (this) {
    PasswordStrength.empty => '',
    PasswordStrength.weak => 'Weak',
    PasswordStrength.fair => 'Fair',
    PasswordStrength.good => 'Good',
    PasswordStrength.strong => 'Strong',
  };

  double get progress => switch (this) {
    PasswordStrength.empty => 0.0,
    PasswordStrength.weak => 0.25,
    PasswordStrength.fair => 0.5,
    PasswordStrength.good => 0.75,
    PasswordStrength.strong => 1.0,
  };
}

class AuthValidators {
  AuthValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _upperRegex = RegExp(r'[A-Z]');
  static final RegExp _lowerRegex = RegExp(r'[a-z]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');
  static final RegExp _specialRegex = RegExp(r'[^A-Za-z0-9]');

  static String? validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Full name is required.';
    }
    if (value != value.trim()) {
      return 'Full name cannot start or end with spaces.';
    }
    if (value.trim().length < 2) {
      return 'Full name must be at least 2 characters.';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email address is required.';
    }
    if (value != value.trim()) {
      return 'Email cannot start or end with spaces.';
    }
    if (!_emailRegex.hasMatch(value.trim())) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  static String? validateLoginPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required.';
    }
    return null;
  }

  static String? validateRegistrationPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required.';
    }
    if (value.length < 8) {
      return 'Password must be at least 8 characters.';
    }
    if (!_upperRegex.hasMatch(value) ||
        !_lowerRegex.hasMatch(value) ||
        !_digitRegex.hasMatch(value) ||
        !_specialRegex.hasMatch(value)) {
      return 'Use uppercase, lowercase, number, and special character.';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password.';
    }
    if (value != password) {
      return 'Passwords do not match.';
    }
    return null;
  }

  static String? validateOptionalPhotoUrl(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (value != trimmed) {
      return 'URL cannot start or end with spaces.';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return 'Enter a valid http:// or https:// image URL.';
    }
    return null;
  }

  static const int maxProfileImageBytes = 5 * 1024 * 1024;
  static const List<String> allowedImageExtensions = [
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  ];

  static String? validateProfileImageFile({
    required String fileName,
    required int byteLength,
  }) {
    final lower = fileName.trim().toLowerCase();
    final hasValidExt = allowedImageExtensions.any(lower.endsWith);
    if (!hasValidExt) {
      return 'Unsupported image format. Choose JPG, JPEG, PNG, or WEBP.';
    }
    if (byteLength <= 0) {
      return 'Selected image file is empty.';
    }
    if (byteLength > maxProfileImageBytes) {
      return 'Image must be 5 MB or smaller.';
    }
    return null;
  }

  static PasswordStrength evaluatePasswordStrength(String password) {
    if (password.isEmpty) return PasswordStrength.empty;

    var score = 0;
    if (password.length >= 8) score++;
    if (_upperRegex.hasMatch(password) && _lowerRegex.hasMatch(password)) {
      score++;
    }
    if (_digitRegex.hasMatch(password)) score++;
    if (_specialRegex.hasMatch(password)) score++;

    return switch (score) {
      0 || 1 => PasswordStrength.weak,
      2 => PasswordStrength.fair,
      3 => PasswordStrength.good,
      _ => PasswordStrength.strong,
    };
  }
}
