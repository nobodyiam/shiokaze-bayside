import React from 'react';
import {AbsoluteFill, Img, OffthreadVideo, Sequence, interpolate, staticFile, useCurrentFrame} from 'remotion';
import {Audio} from '@remotion/media';

const shots = [
  {take: 'tunnel', from: 0, end: 53, name: 'Tunnel pass'},
  {take: 'bend', from: 53, end: 120, name: 'Race for the inside'},
  {take: 'bridge', from: 120, end: 270, name: 'Over the bridge'},
  {take: 'cockpit', from: 270, end: 480, name: 'Behind the glass'},
  {take: 'exit', from: 480, end: 660, name: 'Out of the tunnel'},
  {take: 'night', from: 660, end: 720, name: 'Into the harbor'},
];

const grade = {filter: 'contrast(1.08) saturate(1.08)'};

const EndTitle: React.FC = () => {
  const frame = useCurrentFrame();
  const reveal = interpolate(frame, [0, 7], [0, 1], {extrapolateRight: 'clamp'});
  return (
    <AbsoluteFill style={{opacity: reveal}}>
      <AbsoluteFill style={{background: 'radial-gradient(ellipse at 9% 92%, rgba(3,10,19,.78), transparent 49%)'}} />
      <Img src={staticFile('title.png')} style={{position: 'absolute', width: 580, left: 102, bottom: 69,
        transform: `translateY(${(1 - reveal) * 12}px)`}} />
    </AbsoluteFill>
  );
};

const HarborFilm: React.FC<{opening: boolean}> = ({opening}) => (
  <AbsoluteFill style={{backgroundColor: '#0b0c0e'}}>
    {(opening ? shots.slice(0, 2) : shots).map(({take, from, end, name}) => (
      <Sequence key={take} name={name} from={from} durationInFrames={end - from}>
        <OffthreadVideo muted style={grade} src={staticFile(`takes/${take}.mp4`)} trimBefore={4} />
      </Sequence>
    ))}
    {!opening && <Sequence from={660} durationInFrames={60}><EndTitle /></Sequence>}
    <Audio src={staticFile(opening ? 'takes/opening-mix.wav' : 'takes/trailer-mix.wav')} />
  </AbsoluteFill>
);

export const Opening: React.FC = () => <HarborFilm opening />;
export const Trailer: React.FC = () => <HarborFilm opening={false} />;
