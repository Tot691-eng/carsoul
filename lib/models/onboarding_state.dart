/// Модель состояния onboarding
class OnboardingState {
  final int? carId;
  final int step;
  final Map<String, dynamic> collectedData;
  final List<String> questions;
  final String? currentQuestion;
  final bool isComplete;

  OnboardingState({
    this.carId,
    required this.step,
    required this.collectedData,
    required this.questions,
    this.currentQuestion,
    required this.isComplete,
  });

  factory OnboardingState.fromJson(Map<String, dynamic> json) {
    return OnboardingState(
      carId: json['car_id'] as int?,
      step: json['step'] as int? ?? 0,
      collectedData: Map<String, dynamic>.from(json['collected_data'] as Map? ?? {}),
      questions: List<String>.from(json['questions'] as List? ?? []),
      currentQuestion: json['current_question'] as String?,
      isComplete: json['is_complete'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'car_id': carId,
      'step': step,
      'collected_data': collectedData,
      'questions': questions,
      'current_question': currentQuestion,
      'is_complete': isComplete,
    };
  }
}
