%{!?qtc_qmake:%define qtc_qmake %qmake}
%{!?qtc_qmake5:%define qtc_qmake5 %qmake5}
%{!?qtc_make:%define qtc_make make}
%{?qtc_builddir:%define _builddir %qtc_builddir}

Name:       harbour-filmfaenger
Summary:    Video downloader (yt-dlp) for Sailfish OS
Version:    0.3.10
Release:    1
Group:      Applications/Multimedia
License:    MIT
URL:        https://github.com/TrulloF/harbour-filmfaenger
Source0:    %{name}-%{version}.tar.bz2

BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(sailfishapp) >= 0.0.10
BuildRequires:  desktop-file-utils


Requires:   sailfishsilica-qt5 >= 0.10.9
# This line pulls in dependency on python3
Requires:   pyotherside-qml-plugin-python3-qt5
# QML Nemo plugins used
Requires:   nemo-qml-plugin-notifications-qt5
Requires:   nemo-qml-plugin-dbus-qt5
# merges separate video and audio streams
Requires:   ffmpeg-tools


%description
%{summary}

Filmfaenger (SailYT-DL) downloads videos with yt-dlp and plays them with Flimmer.
It is a fork of Vodman by Jean Gressmann.

%files
%defattr(-,root,root,-)
%attr(0755,root,root) %{_bindir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/dbus-1/services/io.github.trullof.harbour-filmfaenger.service
%{_datadir}/icons/hicolor/*/apps/%{name}.png
%{_datadir}/%{name}/qml/*
%{_datadir}/%{name}/icons/*
%{_datadir}/%{name}/COPYING*
%{_datadir}/%{name}/translations/*

%define __provides_exclude_from ^%{_datadir}/.*$

%prep
%setup -q -n %{name}-%{version}

%build
%qtc_qmake5
%qtc_make %{?_smp_mflags}

%install
rm -rf %{buildroot}
%qmake5_install

