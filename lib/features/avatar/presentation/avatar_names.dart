import '../../../l10n/app_localizations.dart';
import '../domain/avatar_preset.dart';

extension AvatarNames on AppLocalizations {
  String avatarPresetName(AvatarPreset preset) => switch (preset) {
    AvatarPreset.faceSmile => avatarPresetFaceSmile,
    AvatarPreset.faceWink => avatarPresetFaceWink,
    AvatarPreset.faceLaugh => avatarPresetFaceLaugh,
    AvatarPreset.faceCool => avatarPresetFaceCool,
    AvatarPreset.faceSleepy => avatarPresetFaceSleepy,
    AvatarPreset.faceSurprised => avatarPresetFaceSurprised,
    AvatarPreset.faceShy => avatarPresetFaceShy,
    AvatarPreset.faceTongue => avatarPresetFaceTongue,
    AvatarPreset.cat => avatarPresetCat,
    AvatarPreset.bear => avatarPresetBear,
    AvatarPreset.bunny => avatarPresetBunny,
    AvatarPreset.fox => avatarPresetFox,
    AvatarPreset.panda => avatarPresetPanda,
    AvatarPreset.frog => avatarPresetFrog,
    AvatarPreset.chick => avatarPresetChick,
    AvatarPreset.penguin => avatarPresetPenguin,
    AvatarPreset.owl => avatarPresetOwl,
    AvatarPreset.fish => avatarPresetFish,
    AvatarPreset.star => avatarPresetStar,
    AvatarPreset.heart => avatarPresetHeart,
    AvatarPreset.flower => avatarPresetFlower,
    AvatarPreset.sun => avatarPresetSun,
    AvatarPreset.moon => avatarPresetMoon,
    AvatarPreset.cloud => avatarPresetCloud,
  };
}
