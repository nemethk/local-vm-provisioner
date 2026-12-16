# Settings for the base image only. They are not part of the base module,
# because each VM's own configuration has to set them itself.
{
  # The release a VM was first installed with. Never change it on an existing VM.
  system.stateVersion = "26.11";
}
