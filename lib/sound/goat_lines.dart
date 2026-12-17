/// What the goat shouts when riders go by. Clean enough for any age, and
/// without a name in it, because a recording cannot know who the rider is.
/// The voice recordings are made from these words.
library;

/// A moment of the ride that the goat has something to say about.
enum Moment { overtook, overtaken }

const goatMoments = <Moment, List<String>>{
  Moment.overtook: [
    'Eat my dust!',
    'Bye bye, slowpoke!',
    'Too easy, kid!',
    'Wave goodbye!',
    'See you at the finish!',
    'Is that all you got?',
    'Smell you later!',
    'Nothing to see here, move along!',
  ],
  Moment.overtaken: [
    'Hey! Don’t let them get away!',
    'Are you going to take that?',
    'Chase them down, kid!',
    'Wake up, legs!',
    'Grab that wheel!',
    'Who let the speedster out?',
    'Not on my watch!',
    'Dig in! Dig in!',
  ],
};

/// The id of the recording of one of [goatMoments]'s lines.
String momentId(Moment moment, int index) => '${moment.name}_$index';

/// The id of the recording of the coach's words: the words themselves, in
/// lower case, with anything but letters and numbers turned to one dash.
String wordsId(String words) {
  final id = words
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return id.length > 60 ? id.substring(0, 60) : id;
}
