/// <summary>
///   Contract for operating a screen by voice. It knows no engine.
/// </summary>
/// <remarks>
///   Warning: the names are not named after technologies. Putting technology names into the contract, like
///   <c>ISupportSTT</c> or <c>ISupportTTS</c>, makes the contract name wrong when the technology changes: the reading
///   side may be SAPI or Supertonic, and the text receiving side may be STT or simply typing.
///   What a screen has to answer is "what can it do", not "which engine does it use".
///
///   Warning: why it is one contract and not split in two: keeping reading and dictation separate raises the
///   interfaces <c>TCustomForm</c> carries from 7 to 9, while in fact the same screen does both. A screen that does
///   only one of them leaves the other at its default implementation.
///
///   Warning: this unit holds only the contract (no implementation, engine or UI). That is what lets it live in
///   <c>FBCore</c> without a dependency on controls, AI or voice engines.
/// </remarks>
unit System.Voice;

interface

type
  /// <summary>
  ///   A screen that can be operated by voice. Used when the framework asks any form.
  /// </summary>
  /// <remarks>
  ///   Global voice commands (such as '이 화면 읽어줘' "read this screen" or '받아쓰기' "dictation") must work
  ///   without knowing which form is active: that polymorphism is why this interface exists. Code that knows one
  ///   screen directly just calls that form's methods and does not need this.
  /// </remarks>
  IVoiceTarget = interface
    ['{2E7A9C41-5B36-4D08-9F1A-7C4E2B85A0D3}']

    /// <summary>
    ///   Text that describes this screen by sound.
    /// </summary>
    /// <returns>Text to read. An empty string means there is nothing to read.</returns>
    /// <remarks>
    ///   Warning: the screen knows best what to read. Building it from outside by scanning the controls cannot know
    ///   the order, grouping or omissions, and gives a list that makes no sense when read.
    ///   Keep the default implementation if it is good enough, and override only on screens where it is not.
    /// </remarks>
    function VoiceDescribe: string;

    /// <summary>
    ///   Applies dictated text to this screen.
    /// </summary>
    /// <param name="AText">Text that came from voice.</param>
    /// <returns><c>True</c> if applied. <c>False</c> means this screen cannot handle the words.</returns>
    /// <remarks>
    ///   Warning: "applied" does not mean "committed". Values from voice are normally misheard (they are especially
    ///   weak with numbers and homophones), so fixing them as soon as they are entered lets wrong values in silently.
    ///   The implementer must give the person a chance to check.
    ///   <para>If <c>False</c> is returned, the caller can ask another screen or ask the user again: do not swallow it
    ///   silently.</para>
    /// </remarks>
    function VoiceApply(const AText: string): Boolean;
  end;

implementation

end.
